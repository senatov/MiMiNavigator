// DualDirectoryScanner+Attempts.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 13.06.2026.
// Description: Local scan attempts, preview publishing and scan result diagnostics.

import FileModelKit
import Foundation

extension DualDirectoryScanner {
    // MARK: - Perform Local Scan Attempts
    func performLocalScanAttempts(
        _ urls: [URL],
        originalURL: URL,
        context: ScanAttemptContext
    ) async {
        for (index, url) in urls.enumerated() {
            guard !Task.isCancelled else { return }
            guard validateDirectoryURL(url) else { continue }
            log.info("[Scan] attempt \(index + 1)/\(urls.count): \(url.path)")
            let result = await performScanAttempt(
                at: url,
                attemptNumber: index + 1,
                context: context
            )
            if result == .stop { return }
        }
        guard isCurrentGeneration(context.generation, for: context.side) else { return }
        let denied = FileManager.default.fileExists(atPath: originalURL.path) && !FileManager.default.isReadableFile(atPath: originalURL.path)
        await MainActor.run {
            guard appState.url(for: context.side) == originalURL else { return }
            appState[panel: context.side].listingFailure = denied ? .denied : .unreadable
        }
        let durationText = String(format: "%.3f", Date().timeIntervalSince(context.scanStart))
        log.debug("[Scan] finished without access side=\(context.side) path='\(originalURL.path)' gen=\(context.generation) in \(durationText)s")
    }

    // MARK: - Perform Scan Attempt
    private func performScanAttempt(
        at url: URL,
        attemptNumber: Int,
        context: ScanAttemptContext
    ) async -> ScanAttemptResult {
        let activity = DiagnosticActivity.shared.begin("scan:\(context.side):\(url.lastPathComponent)")
        var outcome = "failed"
        defer { DiagnosticActivity.shared.end(activity, outcome: outcome) }
        do {
            let attemptStart = Date()
            let isInsideArchive = await MainActor.run { appState.archiveState(for: context.side).isInsideArchive }
            let stamp = isInsideArchive ? nil : RecentDirectoryCache.Stamp(url.path)
            let sorted = try await scanAndSortDirectory(
                at: url,
                side: context.side,
                showHidden: context.showHidden,
                sortKey: context.sortKey,
                sortAsc: context.sortAsc
            )
            guard !Task.isCancelled else {
                outcome = "cancelled"
                return .stop
            }
            let scanDuration = Date().timeIntervalSince(attemptStart)
            guard isCurrentGeneration(context.generation, for: context.side) else {
                outcome = "stale"
                logStaleScan(context, phase: "scan")
                return .stop
            }
            await publishPreviewIfNeeded(sorted, scannedPath: url.path, context: context)
            guard isCurrentGeneration(context.generation, for: context.side) else {
                outcome = "stale"
                logStaleScan(context, phase: "preview")
                return .stop
            }
            guard await MainActor.run(body: { !appState.isTerminating }) else {
                outcome = "terminating"
                log.info("[Scan] publish skipped: app is terminating for \(context.side)")
                return .stop
            }
            let rows = stamp.map { _ in sorted.map(DirectoryListingRow.init(file:)) }
            await publishScanResult(sorted, url: url, scanDuration: scanDuration, context: context)
            if let stamp, let rows {
                let showHidden = context.showHidden
                Task(priority: .utility) {
                    await RecentDirectoryCache.shared.storeListing(
                        rows, at: url.path, showHidden: showHidden, stamp: stamp, scannedAt: attemptStart)
                }
            }
            outcome = "published"
            return .stop
        } catch is CancellationError {
            outcome = "cancelled"
            return .stop
        } catch let error as ScanTimeoutError {
            outcome = "timeout"
            log.warning("[Scan] \(error.localizedDescription); trying cache fallback")
            await serveCachedOnTimeout(
                url: url,
                side: context.side,
                generation: context.generation,
                showHidden: context.showHidden
            )
            return .stop
        } catch let error as NSError {
            if isPermissionDeniedError(error) {
                outcome = "permission"
                log.debug("[Scan] permission denied; trying bookmark recovery for \(url.path)")
                if !(await requestAndRetryAccess(for: url, side: context.side)) {
                    await MainActor.run {
                        if appState.url(for: context.side) == url { appState[panel: context.side].listingFailure = .denied }
                        InAppNoticeCenter.shared.showError(title: "Access denied", message: url.path)
                    }
                }
                return .stop
            }
            log.error("[Scan] attempt \(attemptNumber) failed: \(error.localizedDescription)")
            return .continueScanning
        }
    }

    // MARK: - Publish Preview
    private func publishPreviewIfNeeded(
        _ files: [CustomFile],
        scannedPath: String,
        context: ScanAttemptContext
    ) async {
        guard files.count > progressivePreviewThreshold else { return }
        guard await isScannedPathCurrent(scannedPath, for: context.side) else {
            logStaleScan(context, phase: "preview-path")
            return
        }
        let preview = Array(files.prefix(progressivePreviewThreshold))
        await MainActor.run {
            applyPreviewFiles(preview, for: context.side)
        }
    }

    // MARK: - Publish Scan Result
    private func publishScanResult(
        _ files: [CustomFile],
        url: URL,
        scanDuration: TimeInterval,
        context: ScanAttemptContext
    ) async {
        let totalDuration = Date().timeIntervalSince(context.scanStart)
        let scanText = String(format: "%.3f", scanDuration)
        let totalText = String(format: "%.3f", totalDuration)
        log.info("[Scan] succeeded path='\(url.path)' items=\(files.count) scan=\(scanText)s total=\(totalText)s")
        let publishStart = Date()
        lastFullScan[context.side] = Date()
        lastScanDuration[context.side] = scanDuration
        await DirectoryContentCache.shared.store(path: url.path, files: files, showHidden: context.showHidden)
        await publishSuccessfulScan(files, scannedPath: url.path, for: context.side)
        logSlowScanIfNeeded(SlowScanMetrics(
            path: url.path,
            side: context.side,
            generation: context.generation,
            itemCount: files.count,
            scanSortDuration: scanDuration,
            publishDuration: Date().timeIntervalSince(publishStart),
            totalDuration: Date().timeIntervalSince(context.scanStart)
        ))
    }

    // MARK: - Log Stale Scan
    private func logStaleScan(_ context: ScanAttemptContext, phase: String) {
        let currentGeneration = scanGeneration[context.side] ?? -1
        log.debug("[Scan] stale \(phase) result side=\(context.side) gen=\(context.generation) current=\(currentGeneration)")
    }

    // MARK: - Scan and Sort Directory
    func scanAndSortDirectory(
        at url: URL,
        side: FavPanelSide,
        showHidden: Bool,
        sortKey: SortKeysEnum,
        sortAsc: Bool
    ) async throws -> [CustomFile] {
        let includeFinderMetadata = await MainActor.run {
            let visible = ColumnLayoutStore.shared.layout(for: side).visibleColumns.map(\.id)
            return visible.contains(.dateLastOpened) || visible.contains(.finderVersion) || visible.contains(.finderComment)
                || sortKey == .dateLastOpened || sortKey == .finderVersion || sortKey == .finderComment
        }
        let scanTask = Task.detached(priority: .userInitiated) {
            try FileScanner.scan(url: url, showHiddenFiles: showHidden, includeFinderMetadata: includeFinderMetadata)
        }
        let timeout = effectiveTimeout(for: url)
        let scanned = try await scanWithTimeout(scanTask, url: url, timeout: timeout)
        _ = await DirectorySizeService.shared.hydrateCachedSizes(for: scanned)
        return FileSortingService.sort(scanned, by: sortKey, bDirection: sortAsc)
    }
}
