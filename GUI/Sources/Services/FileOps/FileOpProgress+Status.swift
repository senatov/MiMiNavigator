// FileOpProgress+Status.swift
// MiMiNavigator
//
// Description: Status text, hybrid ETA and progress display for FileOpProgress.
//   Split out to keep FileOpProgress.swift under the 400-line project limit.

import Foundation

// MARK: - Status & ETA

extension FileOpProgress {

    // MARK: Informative-mode thresholds
    static let informativeElapsed: TimeInterval = 2.0
    static let informativeBytes: Int64 = 256 * 1024 * 1024

    // MARK: ETA state
    /// Stored state lives in FileOpProgress.swift (extensions cannot hold
    /// stored properties): smoothedRateBps, cachedRateBps, cachedETA,
    /// lastETACompute, displayedFraction, lastRefresh.
    /// Hybrid estimate: theoretical nominal rate until enough sample exists,
    /// then the EMA-smoothed measured average. Recomputed at most once per
    /// second so the displayed value stops jumping.
    static let nominalRateBps: Double = 50 * 1024 * 1024
    static let measuredMinBytes: Int64 = 16 * 1024 * 1024
    static let measuredMinElapsed: TimeInterval = 3
    static let refreshInterval: TimeInterval = 0.2

    /// Rich multi-line status with bytes, speed and ETA — only for long-running
    /// operations; small/medium jobs keep the classic short status untouched.
    var showsInformativeStatus: Bool {
        totalBytes >= Self.informativeBytes || elapsed >= Self.informativeElapsed
    }

    func computeETA(now: Date) -> TimeInterval? {
        guard !isCompleted, totalBytes > processedBytes else { return nil }
        guard now.timeIntervalSince(lastETACompute) >= 1 else { return cachedETA }
        lastETACompute = now
        let remaining = Double(totalBytes - processedBytes)
        let measured = averageBps
        if elapsed >= Self.measuredMinElapsed, processedBytes >= Self.measuredMinBytes, measured > 0 {
            smoothedRateBps = smoothedRateBps > 0 ? smoothedRateBps * 0.7 + measured * 0.3 : measured
            cachedRateBps = smoothedRateBps
        } else {
            cachedRateBps = Self.nominalRateBps
        }
        cachedETA = remaining / cachedRateBps
        return cachedETA
    }

    /// Average throughput since start — stable under instant APFS clones,
    /// unlike windowed samples which spiked to absurd GB/s values.
    var averageBps: Double {
        let window = elapsed
        guard window > 0.5, processedBytes > 0 else { return 0 }
        return Double(processedBytes) / window
    }

    func byteCount(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }

    /// Speed display; implausible values (instant APFS clones) are labeled
    /// instead of showing absurd GB/s numbers.
    var speedText: String {
        let rate = cachedRateBps
        guard rate > 0 else { return "" }
        if rate > 2 * 1024 * 1024 * 1024 { return "instant (APFS clone)" }
        return "\(byteCount(Int64(rate)))/s"
    }

    func informativeStatusText(eta: TimeInterval?) -> String {
        guard showsInformativeStatus else {
            return "\(operationType.title) \(min(processedFiles + 1, totalFiles)) / \(totalFiles)"
        }
        let percent = Int((fraction * 100).rounded())
        // Show the directory of the file being copied right now, never the file
        // itself: «Copying: Untitled/abc/cde…/.git/aaa · N of M files».
        let dirLabel: String
        if currentFileName.isEmpty {
            dirLabel = sourceShortDescription ?? ""
        } else {
            dirLabel = middleTruncate(volumeRelativePath((currentFileName as NSString).deletingLastPathComponent))
        }
        let line1 = dirLabel.isEmpty
            ? "\(operationType.title)… \(processedFiles) of \(totalFiles) files"
            : "\(operationType.title): \(dirLabel) · \(processedFiles) of \(totalFiles) files"
        let line2 = totalBytes > 0 ? "\(byteCount(processedBytes)) of \(byteCount(totalBytes)) (\(percent)%)" : ""
        let etaText = eta.map { "≈ \(progressPanel.formatRemainingTime($0)) left" } ?? ""
        let line3 = [speedText, etaText, "elapsed \(progressPanel.formatRemainingTime(elapsed))"]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        return [line1, line2, line3].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    // MARK: - Panel Refresh (throttled)

    func refreshPanel(force: Bool) {
        guard usesProgressPanel, !isCancelled else { return }
        let now = Date()
        guard force || now.timeIntervalSince(lastRefresh) >= Self.refreshInterval else { return }
        lastRefresh = now
        let eta = computeETA(now: now)
        progressPanel.updateStatus(informativeStatusText(eta: eta))
        updateProgressDisplay(eta: eta)
    }

    func updateProgressDisplay(eta: TimeInterval?) {
        guard usesProgressPanel else { return }
        if showsProgressBar {
            // Monotonic within an operation: discovery growing totals must not
            // move the bar backwards; never show full before actual completion.
            let raw = isCompleted ? 1.0 : min(fraction, 0.99)
            displayedFraction = max(displayedFraction, raw)
            let percent = Int((displayedFraction * 100).rounded())
            let detail: String
            if isCompleted {
                detail = "100%"
            } else if let eta {
                detail = "\(percent)% · ≈ \(progressPanel.formatRemainingTime(eta)) left"
            } else {
                detail = "\(percent)%"
            }
            progressPanel.updateProgress(displayedFraction, detail: detail)
        } else {
            progressPanel.hideProgress()
        }
    }
}
