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
    let operationType: FileOpType
    let destinationURL: URL?

    // MARK: - Live state
    var processedFiles: Int = 0
    var skippedFiles: Int = 0
    var processedBytes: Int64 = 0
    var currentFileName: String = ""
    var isCancelled: Bool = false
    var isCompleted: Bool = false
    var usesProgressPanel: Bool = false
    private let progressPanel = ProgressPanel.shared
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
    private var lastRefresh = Date.distantPast
    private static let logFlushInterval: Duration = .milliseconds(300)
    private static let refreshInterval: TimeInterval = 0.2
    private static let maxRecordedTransfers = 50_000
    private static let informativeElapsed: TimeInterval = 2.0
    private static let informativeBytes: Int64 = 256 * 1024 * 1024

    // MARK: - Computed

    var fraction: Double {
        let fileFraction = totalFiles > 0 ? min(Double(processedFiles + skippedFiles) / Double(totalFiles), 1) : 0
        guard totalBytes > 0 else { return fileFraction }
        let byteFraction = min(Double(processedBytes) / Double(totalBytes), 1)
        return byteFraction * 0.7 + fileFraction * 0.3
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
        if ok > 0 { parts.append("\(ok) \(operationType.pastTense)") }
        if skippedFiles > 0 { parts.append("\(skippedFiles) skipped") }
        if errors.count > 0 { parts.append("\(errors.count) failed") }
        return parts.isEmpty ? "Nothing to do" : parts.joined(separator: ", ")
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

    var bytesText: String {
        guard totalBytes > 0 else { return "\(processedFiles) / \(totalFiles)" }
        let done = ByteCountFormatter.string(fromByteCount: processedBytes, countStyle: .file)
        let total = ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
        return "\(done) / \(total)"
    }

    var elapsed: TimeInterval {
        (endTime ?? Date()).timeIntervalSince(startTime)
    }

    var estimatedRemaining: TimeInterval? {
        guard processedBytes > 0, !isCompleted else { return nil }
        let rate = elapsed / Double(processedBytes)
        return Double(totalBytes - processedBytes) * rate
    }

    var showsProgressBar: Bool {
        totalFiles > 1 || totalBytes >= 8 * 1024 * 1024
    }

    // MARK: - Init

    init(totalFiles: Int, totalBytes: Int64, type: FileOpType = .copy, destination: URL? = nil) {
        self.totalFiles = totalFiles
        self.totalBytes = totalBytes
        self.operationType = type
        self.destinationURL = destination
    }

    func setTotals(files: Int, bytes: Int64) {
        totalFiles = files
        totalBytes = bytes
        refreshPanel(force: true)
    }

    /// Grows the totals while a single-pass walk discovers new entries.
    func addDiscovered(files: Int, bytes: Int64) {
        totalFiles += files
        totalBytes += bytes
        refreshPanel(force: false)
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
        isCancelled = true
        cancelToken.cancel()
        endTime = Date()
        guard usesProgressPanel else { return }
        progressPanel.appendLog("Cancelled by user")
        if !progressPanel.isBackground { progressPanel.finish(success: false, message: "Cancelled") }
        log.info("[FileOpProgress] cancelled at \(processedFiles)/\(totalFiles)")
    }

    // MARK: - Silent Cancel

    func cancelSilently() {
        isCancelled = true
        cancelToken.cancel()
        endTime = Date()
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
        isCompleted = true
        endTime = Date()
        flushLog()
        let succeededFiles = processedFiles - errors.count
        if usesProgressPanel {
            progressPanel.finish(
                success: errors.isEmpty,
                message: completionSummary,
                autoClose: errors.isEmpty
            )
        }
        log.info("[FileOpProgress] done: \(succeededFiles) ok, \(skippedFiles) skipped, \(errors.count) errs, \(String(format: "%.1f", elapsed))s")
    }

    func updateStatusOnly(_ text: String) {
        guard usesProgressPanel else { return }
        progressPanel.updateStatus(text)
    }

    // MARK: - Panel Refresh (throttled)

    /// Rich status line with bytes, speed and ETA — only for long-running operations;
    /// small/medium jobs keep the classic short status untouched.
    private var showsInformativeStatus: Bool {
        totalBytes >= Self.informativeBytes || elapsed >= Self.informativeElapsed
    }

    private var liveStatusText: String {
        guard showsInformativeStatus else {
            return "\(operationType.title) \(min(processedFiles + 1, totalFiles)) / \(totalFiles)"
        }
        var parts = ["\(operationType.title) \(min(processedFiles + 1, totalFiles)) / \(totalFiles)"]
        if totalBytes > 0 { parts.append(bytesText) }
        let rate = averageBps
        if rate > 0 {
            parts.append("\(ByteCountFormatter.string(fromByteCount: Int64(rate), countStyle: .file))/s")
        }
        if let eta = estimatedRemaining {
            parts.append("≈ \(progressPanel.formatRemainingTime(eta)) left")
        }
        if !currentFileName.isEmpty {
            parts.append((currentFileName as NSString).lastPathComponent)
        }
        return parts.joined(separator: " • ")
    }

    /// Average throughput since start — stable under instant APFS clones,
    /// unlike windowed samples which spiked to absurd GB/s values.
    private var averageBps: Double {
        let window = elapsed
        guard window > 0.5, processedBytes > 0 else { return 0 }
        return Double(processedBytes) / window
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
    func flushLog() {
        logFlushTask?.cancel()
        logFlushTask = nil
        guard !pendingLogLines.isEmpty else { return }
        let lines = pendingLogLines
        pendingLogLines.removeAll(keepingCapacity: true)
        for line in lines { progressPanel.appendLog(line) }
    }

    private func refreshPanel(force: Bool) {
        guard usesProgressPanel, !isCancelled else { return }
        let now = Date()
        guard force || now.timeIntervalSince(lastRefresh) >= Self.refreshInterval else { return }
        lastRefresh = now
        progressPanel.updateStatus(liveStatusText)
        updateProgressDisplay()
    }

    private func updateProgressDisplay() {
        guard usesProgressPanel else { return }
        if showsProgressBar {
            // Never display a full bar before the operation actually finished:
            // with dynamic totals the raw fraction pins near 1.0 mid-flight.
            let shown = isCompleted ? 1.0 : min(fraction, 0.99)
            progressPanel.updateProgress(shown)
        } else {
            progressPanel.hideProgress()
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
