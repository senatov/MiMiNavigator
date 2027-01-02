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
    /// Hybrid estimate: clearly labeled nominal rate until enough sample exists,
    /// then the EMA-smoothed measured average. Recomputed at most once per second.
    static let nominalRateBps: Double = 50 * 1024 * 1024
    static let measuredMinBytes: Int64 = 16 * 1024 * 1024
    static let measuredMinElapsed: TimeInterval = 3
    static let refreshInterval: TimeInterval = 0.2

    // MARK: - Exact Total Policy
    var hasExactProgressTotal: Bool {
        !isDiscovering || (hasKnownDirectoryEstimate && knownTotalIsRecursive)
    }

    /// Rich multi-line status with bytes, speed and ETA — only for long-running
    /// operations; small/medium jobs keep the classic short status untouched.
    var showsInformativeStatus: Bool {
        if isDiscovering, !hasExactProgressTotal { return true }
        return effectiveTotalBytes >= Self.informativeBytes || elapsed >= Self.informativeElapsed
    }

    func computeETA(now: Date) -> TimeInterval? {
        guard !isCompleted else {
            cachedETA = nil
            return nil
        }
        guard now.timeIntervalSince(lastETACompute) >= 1 else {
            return hasExactProgressTotal ? cachedETA : nil
        }
        lastETACompute = now
        let measured = averageBps
        if elapsed >= Self.measuredMinElapsed, processedBytes >= Self.measuredMinBytes, measured > 0 {
            smoothedRateBps = smoothedRateBps > 0 ? smoothedRateBps * 0.7 + measured * 0.3 : measured
            cachedRateBps = smoothedRateBps
            rateIsMeasured = true
        } else {
            cachedRateBps = Self.nominalRateBps
            rateIsMeasured = false
        }
        guard hasExactProgressTotal, effectiveTotalBytes > processedBytes else {
            cachedETA = nil
            return nil
        }
        let remaining = Double(effectiveTotalBytes - processedBytes)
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

    /// Speed display always identifies whether the rate is nominal or measured.
    var speedText: String {
        let rate = cachedRateBps
        guard rate > 0 else { return "speed: measuring…" }
        if rateIsMeasured, rate > 2 * 1024 * 1024 * 1024 { return "instant (APFS clone)" }
        let formatted = "\(byteCount(Int64(rate)))/s"
        return rateIsMeasured ? "\(formatted) avg" : "~\(formatted) nominal"
    }

    func informativeStatusText(eta: TimeInterval?) -> String {
        guard showsInformativeStatus else {
            return "\(operationType.title) \(min(processedFiles + 1, totalFiles)) / \(totalFiles)"
        }
        let percent = Int((currentDisplayFraction * 100).rounded())
        let dirLabel: String
        if currentFileName.isEmpty {
            dirLabel = sourceShortDescription ?? ""
        } else {
            dirLabel = middleTruncate(volumeRelativePath((currentFileName as NSString).deletingLastPathComponent))
        }
        let fileProgress: String
        if isDiscovering, !hasExactProgressTotal {
            fileProgress = L10n.Progress.discoveryFiles(totalFiles, processedFiles, operationType.pastTense)
        } else if isDiscovering {
            fileProgress = "\(processedFiles) of \(totalFiles) files discovered"
        } else {
            fileProgress = "\(processedFiles) of \(totalFiles) files"
        }
        let line1 = dirLabel.isEmpty
            ? "\(operationType.title)… \(fileProgress)"
            : "\(operationType.title): \(dirLabel) · \(fileProgress)"
        let total = effectiveTotalBytes
        let line2: String
        if isDiscovering, !hasExactProgressTotal, total > 0 {
            line2 = L10n.Progress.discoveryBytes(byteCount(processedBytes), operationType.pastTense,
                                                 byteCount(total), estimated: hasKnownDirectoryEstimate)
        } else if total > 0 {
            let formattedTotal = byteCount(total)
            let totalText: String
            if isDiscovering {
                let qualifier = hasKnownDirectoryEstimate
                    ? (knownTotalIsRecursive ? "cached" : "estimated")
                    : "discovered"
                totalText = "≈ \(formattedTotal) (\(qualifier))"
            } else {
                totalText = formattedTotal
            }
            let remaining = max(0, total - processedBytes)
            let remainingText: String
            if !isCompleted, remaining > 0 {
                remainingText = isDiscovering ? " · ≈ \(byteCount(remaining)) left" : " · \(byteCount(remaining)) left"
            } else {
                remainingText = ""
            }
            line2 = "\(byteCount(processedBytes)) of \(totalText) (\(percent)%)\(remainingText)"
        } else {
            line2 = ""
        }
        let etaText: String
        if isDiscovering, !hasExactProgressTotal {
            etaText = ""
        } else if let eta {
            etaText = "≈ \(progressPanel.formatRemainingTime(eta)) left"
        } else {
            etaText = "ETA: measuring…"
        }
        let line3 = [speedText, etaText, "elapsed \(progressPanel.formatRemainingTime(elapsed))"]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        return [line1, line2, line3].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    // MARK: - Panel Refresh (throttled)

    func refreshPanel(force: Bool) {
        guard usesProgressPanel, !isCancelled, !isCompleted else { return }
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
            if isDiscovering, !hasExactProgressTotal {
                displayedFraction = 0
                progressPanel.updateProgress(nil, detail: L10n.Progress.discoveringTotal)
                return
            }
            // Newly discovered bytes can revise the total in either direction.
            // Show that correction instead of freezing a misleading monotonic bar.
            displayedFraction = currentDisplayFraction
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
