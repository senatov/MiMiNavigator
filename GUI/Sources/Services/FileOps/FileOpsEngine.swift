// FileOpsEngine.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 11.03.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Unified async engine for copy/move/delete.
//   Strategy dispatch + public API. Implementations split into extensions.

import Foundation

// MARK: - File Operations Engine

@MainActor
final class FileOpsEngine {

    static let shared = FileOpsEngine()

    struct IOResult: Sendable {
        let bytes: Int64
        let diagnostic: FileOperationDiagnosticInfo?
        var succeeded: Bool { diagnostic == nil }
        static func ok(_ bytes: Int64) -> IOResult { IOResult(bytes: bytes, diagnostic: nil) }
        static func fail(_ diagnostic: FileOperationDiagnosticInfo) -> IOResult { IOResult(bytes: 0, diagnostic: diagnostic) }
    }

    var panel: ProgressPanel { .shared }
    let fm = FileManager.default
    let maxConcurrency = 5

    /// conflict handler — set by CntMenuCoord at init.
    /// Called on MainActor when destination file already exists.
    var conflictHandler: ((FileConflictInfo, Int) async -> BatchConflictDecision)?

    private init() {
        log.debug("[FileOpsEngine] init")
    }
}


// MARK: - Public API

extension FileOpsEngine {

    @discardableResult
    func copy(
        items: [URL], to destination: URL, known: [URL: KnownItemInfo]? = nil,
        noticeScope: InAppNotice.Scope = .main
    ) async throws -> FileOpProgress {
        guard let operationLease = ProgressOperationGate.shared.acquire("copy", scope: noticeScope) else {
            throw ProgressOperationGate.shared.rejectionError(for: "copy")
        }
        defer { ProgressOperationGate.shared.release(operationLease) }
        log.info("[FileOpsEngine] copy \(items.count) items → \(destination.path)")
        do {
            let progress = try await performCopy(items: items, to: destination, known: known)
            await DirectorySizeService.shared.invalidateCache(affectedBy: [destination])
            return progress
        } catch {
            await DirectorySizeService.shared.invalidateCache(affectedBy: [destination])
            throw error
        }
    }



    @discardableResult
    func move(
        items: [URL], to destination: URL, known: [URL: KnownItemInfo]? = nil,
        noticeScope: InAppNotice.Scope = .main
    ) async throws -> FileOpProgress {
        guard let operationLease = ProgressOperationGate.shared.acquire("move", scope: noticeScope) else {
            throw ProgressOperationGate.shared.rejectionError(for: "move")
        }
        defer { ProgressOperationGate.shared.release(operationLease) }
        log.info("[FileOpsEngine] move \(items.count) items → \(destination.path)")
        let affectedURLs = items + [destination]
        do {
            let progress = try await performMove(items: items, to: destination, known: known)
            await DirectorySizeService.shared.invalidateCache(affectedBy: affectedURLs)
            return progress
        } catch {
            await DirectorySizeService.shared.invalidateCache(affectedBy: affectedURLs)
            throw error
        }
    }



    @discardableResult
    func delete(items: [URL], noticeScope: InAppNotice.Scope = .main) async throws -> FileOpProgress {
        guard let operationLease = ProgressOperationGate.shared.acquire("delete", scope: noticeScope) else {
            throw ProgressOperationGate.shared.rejectionError(for: "delete")
        }
        defer { ProgressOperationGate.shared.release(operationLease) }
        log.info("[FileOpsEngine] delete \(items.count) items")
        let affectedDirectories = Array(Set(items.map { $0.deletingLastPathComponent() }))
        do {
            let progress = try await performDelete(items: items)
            await DirectorySizeService.shared.invalidateCache(affectedBy: affectedDirectories)
            return progress
        } catch {
            await DirectorySizeService.shared.invalidateCache(affectedBy: affectedDirectories)
            throw error
        }
    }
}


// MARK: - Plan & Execute

extension FileOpsEngine {

    func buildPlan(
        items: [URL],
        destination: URL,
        onScanProgress: (@Sendable (ScanProgress) -> Void)? = nil,
        isCancelled: (@Sendable () -> Bool)? = nil
    ) async -> FileOpPlan {
        let scan = await DirSizeCalculator.scan(items, onProgress: onScanProgress, isCancelled: isCancelled)
        let strategy = FileOpStrategy.detect(scan: scan)
        let executableItems = strategy == .simple
            ? scan.flatList.filter { !$0.isDirectory }.map(\.url)
            : items
        return FileOpPlan(
            items: executableItems, destination: destination, strategy: strategy,
            totalBytes: scan.totalBytes, fileCount: scan.fileCount, flatList: scan.flatList)
    }



    func executeWithPanel(plan: FileOpPlan, operation: FileOpType, existingProgress: FileOpProgress? = nil) async throws -> FileOpProgress {
        let progress = existingProgress ?? FileOpProgress(
            totalFiles: plan.fileCount, totalBytes: plan.totalBytes,
            type: operation, destination: plan.destination)
        progress.setTotals(files: plan.fileCount, bytes: plan.totalBytes)
        if existingProgress == nil {
            showPanel(progress: progress, itemCount: plan.fileCount, operation: String(describing: operation))
        } else {
            panel.updateStatus("\(plan.fileCount) file(s) → \(panel.abbreviatePath(plan.destination.path))")
            progress.updateStatusOnly("Preparing copy…")
        }
        defer { progress.complete() }
        try await executeStrategy(plan: plan, operation: operation, progress: progress)
        return progress
    }



    func executeStrategy(plan: FileOpPlan, operation: FileOpType, progress: FileOpProgress) async throws {
        switch plan.strategy {
        case .simple:
            try await executeSimple(plan: plan, operation: operation, progress: progress)
        case .manySmall:
            try await executeManySmall(plan: plan, operation: operation, progress: progress)
        case .fewLarge:
            try await executeFewLarge(plan: plan, operation: operation, progress: progress)
        }
    }
}
