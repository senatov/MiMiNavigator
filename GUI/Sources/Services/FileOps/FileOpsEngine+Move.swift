// FileOpsEngine+Move.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 14.05.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Move implementation — atomic same-volume + cross-volume fallback.

import Foundation

// MARK: - Move Implementation

extension FileOpsEngine {

    func performMove(
        items: [URL],
        to destination: URL,
        known: [URL: KnownItemInfo]? = nil
    ) async throws -> FileOpProgress {
        let progress = createProgress(items: items, type: .move, destination: destination)
        var memorized: ConflictResolution? = nil
        if items.count == 1,
           let item = items.first,
           let quickProgress = try await performSingleAtomicMoveIfPossible(
               item: item,
               destination: destination,
               progress: progress,
               memorized: &memorized
           )
        {
            return quickProgress
        }
        showPanel(progress: progress, itemCount: items.count, operation: "move")
        if destinationIsReadOnly(destination) {
            reportReadOnlyDestination(progress: progress, destination: destination, operation: .move)
            return progress
        }
        for (index, item) in items.enumerated() {
            guard !progress.isCancelled else { break }
            let remaining = items.count - index
            let resolution: (target: URL, skip: Bool, stop: Bool)
            do {
                resolution = try await resolveConflictIfNeeded(
                    source: item, destination: destination, operation: .move, remaining: remaining,
                    progress: progress, memorized: &memorized)
            } catch {
                // One unresolvable conflict must not abort the whole batch.
                recordFailure(
                    FileOperationDiagnostics.make(
                        operation: .move, source: item,
                        target: destination.appendingPathComponent(item.lastPathComponent), error: error),
                    progress: progress)
                continue
            }
            let (target, skip, stop) = resolution
            if stop { break }
            if skip {
                progress.fileSkipped(name: item.lastPathComponent)
                continue
            }
            progress.setCurrentFile(item.lastPathComponent)
            if await tryAtomicMove(from: item, to: target) {
                progress.fileCompleted(name: item.lastPathComponent, success: true)
                progress.recordCompletedTransfer(from: item, to: target)
            } else if isDirectory(url: item) {
                // Cross-volume directory move: single-pass walk copies with live
                // progress and removes sources post-order (replaces opaque moveItem).
                let token = progress.cancelToken
                let probe = await probeItems([item], known: known)
                guard !token.isCancelled else { break }
                try await executeSinglePass(
                    items: [item], destination: target.deletingLastPathComponent(), operation: .move,
                    progress: progress, probe: probe, topLevelName: target.lastPathComponent)
                if !fm.fileExists(atPath: item.path), fm.fileExists(atPath: target.path) {
                    progress.recordCompletedTransfer(from: item, to: target)
                }
            } else {
                let token = progress.cancelToken
                let plan = await buildPlan(items: [item], destination: destination, isCancelled: { token.isCancelled })
                try await executeFewLarge(plan: plan, operation: .move, progress: progress)
                if !fm.fileExists(atPath: item.path), fm.fileExists(atPath: target.path) {
                    progress.recordCompletedTransfer(from: item, to: target)
                }
            }
        }
        progress.complete()
        return progress
    }

    private func performSingleAtomicMoveIfPossible(
        item: URL,
        destination: URL,
        progress: FileOpProgress,
        memorized: inout ConflictResolution?
    ) async throws -> FileOpProgress? {
        let resolution: (target: URL, skip: Bool, stop: Bool)
        do {
            resolution = try await resolveConflictIfNeeded(
                source: item,
                destination: destination,
                operation: .move,
                remaining: 1,
                progress: progress,
                memorized: &memorized
            )
        } catch {
            recordFailure(
                FileOperationDiagnostics.make(
                    operation: .move, source: item,
                    target: destination.appendingPathComponent(item.lastPathComponent), error: error),
                progress: progress)
            progress.complete()
            return progress
        }
        let (target, skip, stop) = resolution
        if stop {
            return progress
        }
        if skip {
            progress.fileSkipped(name: item.lastPathComponent)
            progress.complete()
            return progress
        }
        guard await tryAtomicMove(from: item, to: target) else {
            return nil
        }
        progress.fileCompleted(name: item.lastPathComponent, success: true)
        progress.recordCompletedTransfer(from: item, to: target)
        progress.complete()
        return progress
    }



    func tryAtomicMove(from source: URL, to target: URL) async -> Bool {
        await Task.detached(priority: .userInitiated) {
            Self.performSameVolumeMove(from: source, to: target)
        }.value
    }



    nonisolated static func performSameVolumeMove(from source: URL, to target: URL) -> Bool {
        guard isSameVolume(source: source, target: target) else { return false }
        do {
            try FileManager.default.moveItem(at: source, to: target)
            return true
        } catch {
            log.warning("[FileOpsEngine] atomic move failed source='\(source.path)' target='\(target.path)' error=\(error.localizedDescription)")
            return false
        }
    }



    nonisolated static func isSameVolume(source: URL, target: URL) -> Bool {
        guard let sourceVolume = try? source.resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier else {
            log.debug("[FileOpsEngine] isSameVolume source volume unavailable path='\(source.path)'")
            return false
        }
        guard let targetVolume = try? target.deletingLastPathComponent().resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier else {
            log.debug("[FileOpsEngine] isSameVolume target volume unavailable path='\(target.path)'")
            return false
        }
        return sourceVolume.isEqual(targetVolume)
    }
}
