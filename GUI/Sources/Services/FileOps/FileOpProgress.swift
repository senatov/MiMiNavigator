// FileOpProgress.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 11.03.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Observable progress state for file operations — drives the progress panel

import Foundation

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

    // MARK: - Timing
    let startTime: Date = Date()
    var endTime: Date?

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
        updateProgressDisplay()
    }

    // MARK: - Updates (call from workers via MainActor hop)

    func setCurrentFile(_ name: String) {
        currentFileName = name
        guard usesProgressPanel, !isCancelled else { return }
        progressPanel.updateStatus("\(operationType.title) \(processedFiles + 1) / \(totalFiles): \(name)")
        updateProgressDisplay()
    }

    func add(bytes: Int64) {
        processedBytes += bytes
        guard usesProgressPanel else { return }
        updateProgressDisplay()
    }

    func fileCompleted(name: String, success: Bool, error: String? = nil, sourcePath: String? = nil) {
        processedFiles += 1
        if !success, let err = error {
            errors.append(FileOpErrorInfo(fileName: name, error: err, sourcePath: sourcePath))
            guard usesProgressPanel, !isCancelled else { return }
            progressPanel.appendLog("Failed: \(name) - \(err)")
        } else {
            guard usesProgressPanel, !isCancelled else { return }
            progressPanel.appendLog("\(operationType.pastTense.capitalized): \(name)")
        }
        progressPanel.updateStatus(statusText)
        updateProgressDisplay()
    }

    // MARK: - Batch Completion
    func batchCompleted(count: Int) {
        processedFiles += count
        guard usesProgressPanel, !isCancelled else { return }
        progressPanel.appendLog("Moved \(count) items to Trash")
        progressPanel.updateStatus(statusText)
        updateProgressDisplay()
    }

    func recordCompletedTransfer(from source: URL, to destination: URL) {
        guard operationType != .delete || totalFiles < FileOpsEngine.bulkDeleteThreshold else { return }
        completedTransfers.append(FileOpTransfer(source: source, destination: destination))
    }

    func fileSkipped(name: String) {
        skippedFiles += 1
        guard usesProgressPanel else { return }
        progressPanel.appendLog("Skipped: \(name)")
        progressPanel.updateStatus(statusText)
        updateProgressDisplay()
    }

    func cancel() {
        isCancelled = true
        endTime = Date()
        guard usesProgressPanel else { return }
        progressPanel.appendLog("Cancelled by user")
        if !progressPanel.isBackground { progressPanel.finish(success: false, message: "Cancelled") }
        log.info("[FileOpProgress] cancelled at \(processedFiles)/\(totalFiles)")
    }

    // MARK: - Silent Cancel

    func cancelSilently() {
        isCancelled = true
        endTime = Date()
        if usesProgressPanel && !progressPanel.isBackground {
            progressPanel.hide()
        }
        log.info("[FileOpProgress] silently cancelled at \(processedFiles)/\(totalFiles)")
    }

    func complete() {
        guard !isCancelled else { return }
        isCompleted = true
        endTime = Date()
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

    private func updateProgressDisplay() {
        guard usesProgressPanel else { return }
        if showsProgressBar {
            progressPanel.updateProgress(fraction)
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
