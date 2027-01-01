// FileOpsEngine+ManySmall.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 14.05.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: ManySmall strategy — parallel TaskGroup for batches > 50 files.

import Foundation

// MARK: - Resolved entry for pre-scanned conflict resolution

struct ResolvedEntry: Sendable {
    let source: URL
    let target: URL
    let size: Int64
    var isLarge: Bool { size > FileOpStrategy.largeFileThreshold }
}

// MARK: - Strategy: ManySmall

extension FileOpsEngine {

    func executeManySmall(plan: FileOpPlan, operation: FileOpType, progress: FileOpProgress) async throws {
        await createDirectoryStructure(plan: plan)
        var memorized: ConflictResolution? = nil
        let fileEntries = plan.flatList.filter { !$0.isDirectory }
        var smallBatch: [ResolvedEntry] = []
        var largeBatch: [ResolvedEntry] = []
        for (index, entry) in fileEntries.enumerated() {
            guard !progress.isCancelled else { break }
            let remaining = fileEntries.count - index
            let targetDir = plan.destination.appendingPathComponent(
                (entry.relativePath as NSString).deletingLastPathComponent)
            let targetURL = targetDir.appendingPathComponent(entry.url.lastPathComponent)
            let resolved: ResolvedEntry
            if fm.fileExists(atPath: targetURL.path) {
                let resolution: (target: URL, skip: Bool, stop: Bool)
                do {
                    resolution = try await resolveConflictIfNeeded(
                        source: entry.url, destination: targetDir, operation: operation, remaining: remaining,
                        progress: progress, memorized: &memorized)
                } catch {
                    // One unresolvable conflict must not abort the whole batch.
                    recordFailure(
                        FileOperationDiagnostics.make(
                            operation: operation, source: entry.url, target: targetURL, error: error),
                        progress: progress)
                    continue
                }
                let (finalTarget, skip, stop) = resolution
                if stop { break }
                if skip { progress.fileSkipped(name: entry.url.lastPathComponent); continue }
                resolved = ResolvedEntry(source: entry.url, target: finalTarget, size: entry.size)
            } else {
                resolved = ResolvedEntry(source: entry.url, target: targetURL, size: entry.size)
            }
            if resolved.isLarge {
                largeBatch.append(resolved)
            } else {
                smallBatch.append(resolved)
            }
        }
        try await dispatchSmallBatch(smallBatch, operation: operation, progress: progress)
        try await dispatchLargeBatch(largeBatch, operation: operation, progress: progress)
        if operation == .move { cleanupEmptyDirs(plan: plan) }
    }



    /// parallel dispatch for small files via TaskGroup
    private func dispatchSmallBatch(
        _ batch: [ResolvedEntry],
        operation: FileOpType,
        progress: FileOpProgress
    ) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            var running = 0
            for entry in batch {
                guard !progress.isCancelled else { break }
                if running >= maxConcurrency {
                    try await group.next()
                    running -= 1
                }
                progress.setCurrentFile(entry.source.path)
                group.addTask(priority: .userInitiated) {
                    let result = Self.performIO(from: entry.source, to: entry.target, operation: operation)
                    await MainActor.run {
                        if result.succeeded {
                            if operation == .copy { progress.recordCompletedTransfer(from: entry.source, to: entry.target) }
                            progress.fileCompleted(name: entry.source.lastPathComponent, success: true)
                            progress.add(bytes: result.bytes)
                        } else if let diagnostic = result.diagnostic {
                            self.recordFailure(diagnostic, progress: progress)
                        }
                    }
                }
                running += 1
            }
            try await group.waitForAll()
        }
    }



    /// sequential streamCopy for large files (live byte progress)
    private func dispatchLargeBatch(
        _ batch: [ResolvedEntry],
        operation: FileOpType,
        progress: FileOpProgress
    ) async throws {
        for entry in batch {
            guard !progress.isCancelled else { break }
            progress.setCurrentFile(entry.source.path)
            do {
                let didAtomicMove = operation == .move
                    ? await tryAtomicMove(from: entry.source, to: entry.target)
                    : false
                if didAtomicMove {
                    progress.fileCompleted(name: entry.source.lastPathComponent, success: true)
                    progress.add(bytes: entry.size)
                    continue
                }
                if isDirectory(url: entry.source) {
                    _ = await executeOpaqueDirectory(
                        source: entry.source, target: entry.target,
                        size: entry.size, operation: operation, progress: progress)
                    continue
                }
                try await streamCopy(from: entry.source, to: entry.target, progress: progress)
                if operation == .copy { progress.recordCompletedTransfer(from: entry.source, to: entry.target) }
                if operation == .move { try fm.removeItem(at: entry.source) }
                progress.fileCompleted(name: entry.source.lastPathComponent, success: true)
            } catch {
                if progress.isCancelled || progress.cancelToken.isCancelled { break }
                recordFailure(
                    FileOperationDiagnostics.make(operation: operation, source: entry.source, target: entry.target, error: error),
                    progress: progress)
            }
        }
    }



    func createDirectoryStructure(plan: FileOpPlan) async {
        await Task.detached(priority: .userInitiated) {
            let directories = plan.flatList.filter(\.isDirectory).sorted {
                $0.relativePath.split(separator: "/").count < $1.relativePath.split(separator: "/").count
            }
            for entry in directories {
                let targetDir = plan.destination.appendingPathComponent(entry.relativePath)
                do {
                    try FileManager.default.createDirectory(at: targetDir, withIntermediateDirectories: true)
                } catch {
                    log.error("[FileOpsEngine] create directory failed: \(targetDir.path) — \(error.localizedDescription)")
                }
            }
        }.value
    }
}
