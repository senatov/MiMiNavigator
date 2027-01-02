// FileOpProgress.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 11.03.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Observable progress state for file operations — drives the progress panel

import Foundation

// MARK: - Cancel Token
/// Thread-safe cancellation flag shared with detached scan/copy workers.
final class CancelToken: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }
}

// MARK: - File Operation Progress
/// Thread-safe progress tracker for copy/move/delete operations.
/// UI reads properties from MainActor; workers call `add(bytes:)` from any context.
@MainActor
@Observable
final class FileOpProgress {

    // MARK: - Configured at init
    private(set) var totalFiles: Int
    private(set) var totalBytes: Int64
    private(set) var estimatedTotalBytes: Int64 = 0
    private(set) var isDiscovering = false
    private(set) var hasKnownDirectoryEstimate = false
    private(set) var knownTotalIsRecursive = false
    let operationType: FileOpType
    let destinationURL: URL?
    /// Short «volume/top-dir» source label shown after the operation title.
    var sourceShortDescription: String? = nil

    // MARK: - Live state
    var processedFiles: Int = 0
    var skippedFiles: Int = 0
    var processedBytes: Int64 = 0
    var currentFileName: String = ""
    var isCancelled: Bool = false
    var isCompleted: Bool = false
    var usesProgressPanel: Bool = false
    let progressPanel = ProgressPanel.shared
    var errors: [FileOpErrorInfo] = []
    var replacedCopyDestination = false
    private(set) var completedTransfers: [FileOpTransfer] = []
    let cancelToken = CancelToken()

    // MARK: - Timing
    let startTime: Date = Date()
    var endTime: Date?

    // MARK: - Log Buffering
    /// Per-file panel appends and refreshes dominated small-file copies
    /// (17k files meant 17k MainActor UI updates). Log lines are buffered and
    /// flushed at most every 0.3 s; counters always update immediately.
    private var pendingLogLines: [String] = []
    private var logFlushTask: Task<Void, Never>?
    private static let logFlushInterval: Duration = .milliseconds(300)
    private static let maxRecordedTransfers = 50_000

    // MARK: - Computed

    var fraction: Double {
        // Bytes are the work measure whenever totals are known; the same value
        // drives the bar, the percent text and the ETA so they never disagree.
        let total = effectiveTotalBytes
        if total > 0 { return min(Double(processedBytes) / Double(total), 1) }
        return totalFiles > 0 ? min(Double(processedFiles + skippedFiles) / Double(totalFiles), 1) : 0
    }

    var effectiveTotalBytes: Int64 {
        isDiscovering ? max(totalBytes, estimatedTotalBytes) : totalBytes
    }

    var currentDisplayFraction: Double {
        isCompleted ? 1 : min(fraction, 0.99)
    }

    var statusText: String {
        if isCancelled { return "Cancelled" }
        if isCompleted { return completionSummary }
        return "\(operationType.title) \(min(processedFiles + 1, totalFiles)) / \(totalFiles)"
    }

    /// Detailed summary for completed operations
    var completionSummary: String {
        let ok = processedFiles - errors.count
        var parts: [String] = []
        if ok > 0 { parts.append(L10n.BatchOperation.operationCount(ok, operationType.pastTense)) }
        if skippedFiles > 0 { parts.append(L10n.BatchOperation.operationCount(skippedFiles, L10n.BatchOperation.skipped)) }
        if errors.count > 0 { parts.append(L10n.BatchOperation.operationCount(errors.count, L10n.BatchOperation.failed)) }
        return parts.isEmpty ? L10n.BatchOperation.nothingToDo : parts.joined(separator: " · ")
    }

    var panelCompletionSummary: String {
        L10n.BatchOperation.completedElapsed(completionSummary, progressPanel.formatRemainingTime(elapsed))
    }

    var failureSummary: String {
        guard !errors.isEmpty else { return completionSummary }
        var lines = [completionSummary]
        lines.append(contentsOf: errors.prefix(3).map { "Failed: \($0.error)" })
        if errors.count > 3 {
            lines.append("And \(errors.count - 3) more failure(s)")
        }
        return lines.joined(separator: "\n")
    }

    var elapsed: TimeInterval {
        (endTime ?? Date()).timeIntervalSince(startTime)
    }

    // MARK: - ETA State (used by FileOpProgress+Status.swift)
    var smoothedRateBps: Double = 0
    var cachedRateBps: Double = 0
    var rateIsMeasured = false
    var cachedETA: TimeInterval?
    var lastETACompute = Date.distantPast
    var displayedFraction: Double = 0
    var lastRefresh = Date.distantPast

    var showsProgressBar: Bool {
        totalFiles > 1 || effectiveTotalBytes >= 8 * 1024 * 1024
    }

    // MARK: - Init

    init(totalFiles: Int, totalBytes: Int64, type: FileOpType = .copy, destination: URL? = nil) {
        self.totalFiles = totalFiles
        self.totalBytes = totalBytes
        self.operationType = type
        self.destinationURL = destination
        Self.activeOperationCount += 1
        countedActive = true
    }

    // MARK: - Active Operation Tracking
    /// MainActor-isolated count of live operations; diagnostics use it to
    /// avoid cache trims and other maintenance while a copy is running.
    static var activeOperationCount = 0
    private var countedActive = false

    private func unregisterActive() {
        guard countedActive else { return }
        countedActive = false
        Self.activeOperationCount = max(0, Self.activeOperationCount - 1)
    }

    func setTotals(files: Int, bytes: Int64) {
        totalFiles = files
        totalBytes = bytes
        estimatedTotalBytes = 0
        isDiscovering = false
        hasKnownDirectoryEstimate = false
        knownTotalIsRecursive = false
        displayedFraction = 0
        smoothedRateBps = 0
        cachedRateBps = 0
        rateIsMeasured = false
        cachedETA = nil
        lastETACompute = Date.distantPast
        refreshPanel(force: true)
    }

    /// Grows the totals while a single-pass walk discovers new entries.
    func addDiscovered(files: Int, bytes: Int64) {
        totalFiles += files
        totalBytes += bytes
        refreshPanel(force: false)
    }

    // MARK: - Discovery Totals
    func beginDiscovery(
        files: Int,
        bytes: Int64,
        directoryEstimateBytes: Int64,
        directoryEstimatesAreRecursive: Bool
    ) {
        estimatedTotalBytes = totalBytes + bytes + directoryEstimateBytes
        isDiscovering = true
        hasKnownDirectoryEstimate = directoryEstimateBytes > 0
        knownTotalIsRecursive = directoryEstimatesAreRecursive
        addDiscovered(files: files, bytes: bytes)
        refreshPanel(force: true)
    }

    func finishDiscovery() {
        guard isDiscovering else { return }
        isDiscovering = false
        estimatedTotalBytes = 0
        hasKnownDirectoryEstimate = false
        knownTotalIsRecursive = false
        refreshPanel(force: true)
    }

    // MARK: - Updates (call from workers via MainActor hop)

    func setCurrentFile(_ name: String) {
        currentFileName = name
        refreshPanel(force: false)
    }

    func add(bytes: Int64) {
        processedBytes += bytes
        refreshPanel(force: false)
    }

    func fileCompleted(name: String, success: Bool, error: String? = nil, sourcePath: String? = nil) {
        processedFiles += 1
        if !success, let err = error {
            errors.append(FileOpErrorInfo(fileName: name, error: err, sourcePath: sourcePath))
            enqueueLog("Failed: \(name) - \(err)")
        } else {
            enqueueLog("\(operationType.pastTense.capitalized): \(name)")
        }
        refreshPanel(force: false)
    }

    // MARK: - Batch Completion
    func batchCompleted(count: Int) {
        processedFiles += count
        enqueueLog("Moved \(count) items to Trash")
        refreshPanel(force: false)
    }

    func recordCompletedTransfer(from source: URL, to destination: URL) {
        guard operationType != .delete || totalFiles < FileOpsEngine.bulkDeleteThreshold else { return }
        // Cap undo bookkeeping: millions of URL pairs would pin gigabytes of memory.
        guard completedTransfers.count < Self.maxRecordedTransfers else { return }
        completedTransfers.append(FileOpTransfer(source: source, destination: destination))
    }

    func fileSkipped(name: String) {
        skippedFiles += 1
        enqueueLog("Skipped: \(name)")
        refreshPanel(force: false)
    }

    func cancel() {
        flushLog()
        unregisterActive()
        isCancelled = true
        cancelToken.cancel()
        endTime = Date()
        finishDiscovery()
        guard usesProgressPanel else { return }
        progressPanel.appendLog("Cancelled by user")
        if !progressPanel.isBackground { progressPanel.finish(success: false, message: "Cancelled") }
        log.info("[FileOpProgress] cancelled at \(processedFiles)/\(totalFiles)")
    }

    // MARK: - Silent Cancel

    func cancelSilently() {
        unregisterActive()
        isCancelled = true
        cancelToken.cancel()
        endTime = Date()
        finishDiscovery()
        logFlushTask?.cancel()
        logFlushTask = nil
        pendingLogLines.removeAll()
        if usesProgressPanel && !progressPanel.isBackground {
            progressPanel.hide()
        }
        log.info("[FileOpProgress] silently cancelled at \(processedFiles)/\(totalFiles)")
    }

    func complete() {
        guard !isCancelled, !isCompleted else { return }
        unregisterActive()
        isCompleted = true
        endTime = Date()
        finishDiscovery()
        flushLog()
        let succeededFiles = processedFiles - errors.count
        if usesProgressPanel {
            progressPanel.finish(
                success: errors.isEmpty,
                message: panelCompletionSummary,
                autoClose: errors.isEmpty,
                title: operationType.completedTitle
            )
        }
        log.info("[FileOpProgress] done: \(succeededFiles) ok, \(skippedFiles) skipped, \(errors.count) errs, \(String(format: "%.1f", elapsed))s")
    }

    func updateStatusOnly(_ text: String) {
        guard usesProgressPanel, !isCompleted else { return }
        progressPanel.updateStatus(text)
    }

    // MARK: - Log Buffering

    private func enqueueLog(_ line: String) {
        guard usesProgressPanel, !isCancelled else { return }
        pendingLogLines.append(line)
        guard logFlushTask == nil else { return }
        logFlushTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.logFlushInterval)
            guard !Task.isCancelled else { return }
            self?.flushLog()
        }
    }

    /// Flushes buffered log lines to the panel; called by the flush task and
    /// synchronously on finish/cancel so no line is lost at operation end.
    /// Per-flush volume is capped so a 100k-file batch cannot block the main
    /// thread with one giant text storage append.
    func flushLog() {
        logFlushTask?.cancel()
        logFlushTask = nil
        guard !pendingLogLines.isEmpty else { return }
        let lines = pendingLogLines
        pendingLogLines.removeAll(keepingCapacity: true)
        let maxPerFlush = 400
        if lines.count > maxPerFlush {
            for line in lines.prefix(maxPerFlush) { progressPanel.appendLog(line) }
            progressPanel.appendLog("… \(lines.count - maxPerFlush) more entries …")
        } else {
            for line in lines { progressPanel.appendLog(line) }
        }
    }
}

// MARK: - Error Info
struct FileOpErrorInfo: Identifiable, Sendable {
    let id = UUID()
    let fileName: String
    let error: String
    let sourcePath: String?
}

// MARK: - Completed File Transfer
struct FileOpTransfer: Sendable {
    let source: URL
    let destination: URL
}
