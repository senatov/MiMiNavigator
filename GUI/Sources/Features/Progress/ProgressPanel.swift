// ProgressPanel.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 07.03.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Universal resizable non-modal HUD for long-running ops (archive, file, network).
//   Scrollable log, status line, Cancel→OK btn. Appearance via ProgressPanelAppearance.
//   Panel size persisted in ~/.mimi/progress_appearance.json.

import AppKit

// MARK: - ProgressPanel
@MainActor
final class ProgressPanel: NSObject {
    // MARK: - Singleton
    private static let foreground = ProgressPanel()
    @TaskLocal static var background: ProgressPanel?
    static var shared: ProgressPanel { background ?? foreground }
    static var backgroundWindows: [ObjectIdentifier: ProgressPanel] = [:]

    // MARK: - Layout
    enum Layout {
        static let containerCornerRadius: CGFloat = 12
        static let outerPadding: CGFloat = 14
        static let topInset: CGFloat = 10
        static let iconSize: CGFloat = 22
        static let titleSpacing: CGFloat = 8
        static let statusTopSpacing: CGFloat = 6
        static let progressTopSpacing: CGFloat = 8
        static let progressHeight: CGFloat = 52
        static let logTopSpacing: CGFloat = 8
        static let buttonBottomInset: CGFloat = 10
        static let logCornerRadius: CGFloat = 6
        static let logInset = NSSize(width: 4, height: 4)
        static let logLinePadding: CGFloat = 0
        static let borderWidth: CGFloat = 0.5
        static let buttonMinWidth: CGFloat = 92
        static let buttonHeight: CGFloat = 30
        static let autoCloseCheckboxSpacing: CGFloat = 12
        static let minimumPanelHeight: CGFloat = 200
    }

    // MARK: - UI
    var panel: NSPanel?
    var container: NSView?
    var iconView: NSImageView?
    var titleLabel: NSTextField?
    var statusLabel: NSTextField?
    var progressIndicator: GradientProgressBar?
    var progressHeightConstraint: NSLayoutConstraint?
    var logTextView: NSTextView?
    var scrollView: NSScrollView?
    var actionButton: NSButton?
    var autoCloseCheckbox: NSButton?
    var backgroundEffectView: NSVisualEffectView?
    var logBackgroundEffectView: NSVisualEffectView?
    // MARK: - State
    var isCancelled = false
    var isFinished = false
    private(set) var hasActiveOperation = false
    var autoCloseSuppressedByUser = false
    private(set) var presentationID = UUID()
    var autoCloseGeneration = 0
    var lastActionButtonActionTime: TimeInterval = 0
    var lineCount = 0
    private static let maxLogLines = 2000
    var onCancel: (() -> Void)?
    var eventMonitor: Any?
    var operationKey = "default"
    var autoCloseTask: Task<Void, Never>?
    var framePersistenceTask: Task<Void, Never>?
    var isApplyingProgrammaticFrame = false
    var screenConfigurationAtPresentation = ""
    var progressStartedAt: Date?
    var lastProgressUpdateAt: Date?
    var lastProgressFraction: Double = 0
    var smoothedProgressRate: Double?
    weak var presentationHostWindow: NSWindow?
    let isBackground: Bool
    let historyOnly: Bool
    init(isBackground: Bool = false, historyOnly: Bool = false) {
        self.isBackground = isBackground
        self.historyOnly = historyOnly
        super.init()
    }
    var appearance: ProgressPanelAppearance { .shared }
    var isVisible: Bool { panel?.isVisible == true }

    // MARK: - Operation State
    func markOperationStarted() {
        isFinished = false
        hasActiveOperation = true
    }
    func markOperationFinished() {
        isFinished = true
        hasActiveOperation = false
    }

    // MARK: - Compatibility Helpers
    func reset(title: String, message: String, icon: String = "archivebox.fill") {
        guard !historyOnly else { return }
        if panel == nil { createPanel() }
        isCancelled = false
        markOperationStarted()
        autoCloseSuppressedByUser = false
        lineCount = 0
        operationKey = "reset"
        resetContent(icon: icon, title: title, status: message)
    }

    func setCancelHandler(_ handler: (() -> Void)?) {
        onCancel = handler
        actionButton?.isEnabled = true
        if !isFinished {
            actionButton?.title = "Cancel"
            applyActionButtonStyle(.cancel)
        }
    }

    func appendLine(_ line: String) {
        appendLog(line)
    }
    // MARK: - Show
    func show(
        icon: String = "archivebox.fill",
        title: String,
        status: String,
        operationKey: String? = nil,
        cancelHandler: (() -> Void)? = nil
    ) {
        guard !historyOnly else { return }
        presentationID = UUID()
        let alreadyPresented = isBackground && (panel?.isVisible == true || panel?.isMiniaturized == true)
        presentationHostWindow = currentPresentationHostWindow()
        InfoPopupController.hideAll(reason: "progress-show:\(title)", immediate: true)
        isCancelled = false
        markOperationStarted()
        autoCloseSuppressedByUser = false
        lineCount = 0
        onCancel = cancelHandler
        cancelAutoCloseTimer()
        if framePersistenceTask != nil { persistFrameForCurrentOperation() }
        framePersistenceTask?.cancel()
        framePersistenceTask = nil
        self.operationKey = normalizedOperationKey(operationKey ?? title)
        if panel == nil { createPanel() }
        guard let panel else { return }
        if isBackground { panel.title = title }
        resetContent(icon: icon, title: title, status: status)
        guard !alreadyPresented else { return }
        restoreFrameForCurrentOperation()
        orderPanelAboveHost(panel)
        animatePanelIn(panel)
        log.debug("[ProgressPanel] \(#function) title='\(title)'")
    }

    // MARK: - Bring to Front
    func bringToFront() {
        guard let panel, panel.isVisible else { return }
        WindowPresentationPolicy.apply(isBackground ? .backgroundProgress : .progress, to: panel)
        panel.orderFront(nil)
    }
    // MARK: - Convenience: extraction
    func show(archiveName: String, destinationPath: String, cancelHandler: (() -> Void)? = nil) {
        show(
            icon: "archivebox.fill",
            title: "📦 \(archiveName)",
            status: "Extracting to \(abbreviatePath(destinationPath))…",
            operationKey: "extract",
            cancelHandler: cancelHandler)
    }
    // MARK: - Convenience: packing
    func showPacking(archiveName: String, destinationPath: String, fileCount: Int, cancelHandler: (() -> Void)? = nil) {
        show(
            icon: "archivebox.fill",
            title: "📦 Packing → \(archiveName)",
            status: "Packing \(fileCount) item(s) to \(abbreviatePath(destinationPath))…",
            operationKey: "pack",
            cancelHandler: cancelHandler)
    }
    // MARK: - Convenience: file operation
    func showFileOp(
        icon: String = "doc.on.doc", title: String, itemCount: Int, destination: String, cancelHandler: (() -> Void)? = nil
    ) {
        show(
            icon: icon,
            title: title,
            status: "\(itemCount) item(s) → \(abbreviatePath(destination))…",
            operationKey: title,
            cancelHandler: cancelHandler)
    }
    // MARK: - Append Log Line
    /// Text storage is cleared every maxLogLines lines so a huge batch (100k+ files)
    /// cannot grow the text view without bound; lineCount still tracks the true total
    /// so numbering stays continuous across clears and the finish summary stays accurate.
    /// Scrolling is throttled to every 16th line.
    func appendLog(_ line: String) {
        guard let tv = logTextView else { return }
        lineCount += 1
        if lineCount % Self.maxLogLines == 0 {
            let marker = "… \(lineCount) earlier lines cleared to keep the log bounded …\n"
            tv.textStorage?.setAttributedString(NSAttributedString(string: marker, attributes: logAttributes()))
        }
        scrollView?.isHidden = false
        let entry = "\(lineCount). \(line)\n"
        tv.textStorage?.append(NSAttributedString(string: entry, attributes: logAttributes()))
        if lineCount % 16 == 0 { tv.scrollToEndOfDocument(nil) }
    }

    private func logAttributes() -> [NSAttributedString.Key: Any] {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineBreakMode = .byCharWrapping
        return [
            .font: appearance.logFont,
            .foregroundColor: appearance.logColor,
            .paragraphStyle: paragraphStyle,
        ]
    }

    // MARK: - Append Attributed Log
    func appendAttributedLog(_ content: NSAttributedString) {
        guard let tv = logTextView else { return }
        lineCount += 1
        if lineCount % Self.maxLogLines == 0 {
            let marker = "… \(lineCount) earlier lines cleared to keep the log bounded …\n"
            tv.textStorage?.setAttributedString(NSAttributedString(string: marker, attributes: logAttributes()))
        }
        scrollView?.isHidden = false
        let prefix = NSAttributedString(
            string: "\(lineCount). ",
            attributes: [.font: appearance.logFont, .foregroundColor: appearance.logColor])
        let entry = NSMutableAttributedString(attributedString: prefix)
        entry.append(content)
        entry.append(NSAttributedString(string: "\n", attributes: [.font: appearance.logFont]))
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineBreakMode = .byCharWrapping
        entry.addAttribute(.paragraphStyle, value: paragraphStyle, range: NSRange(location: 0, length: entry.length))
        tv.textStorage?.append(entry)
        if lineCount % 16 == 0 { tv.scrollToEndOfDocument(nil) }
    }

    // MARK: - Update Status
    /// Accepts multi-line text; the status label renders up to 3 lines for
    /// large operations and stays single-line for small ones.
    func updateStatus(_ text: String) {
        guard !isFinished else { return }
        statusLabel?.stringValue = text
    }

    func updateProgress(_ fraction: Double?) {
        updateProgress(fraction, detail: nil)
    }

    /// Preferred for live file operations: the caller supplies a detail string
    /// computed from the same numbers as the status text, so the bar and the
    /// status line never contradict each other.
    func updateProgress(_ fraction: Double?, detail: String?) {
        guard let indicator = progressIndicator else { return }
        setProgressVisible(true)
        if let fraction {
            let clampedFraction = min(max(fraction, 0), 1)
            updateProgressRate(fraction: clampedFraction)
            indicator.setProgress(clampedFraction, detail: detail ?? progressDetailText(fraction: clampedFraction))
        } else {
            indicator.setIndeterminate(detail ?? "Estimating progress…")
        }
    }

    func hideProgress() {
        progressIndicator?.stopAnimating()
        setProgressVisible(false)
    }

    // MARK: - Progress Timing
    func updateProgressRate(fraction: Double) {
        let now = Date()
        if progressStartedAt == nil { progressStartedAt = now }
        if let lastUpdate = lastProgressUpdateAt {
            let elapsed = now.timeIntervalSince(lastUpdate)
            let delta = fraction - lastProgressFraction
            if elapsed >= 0.05, delta > 0 {
                let rate = delta / elapsed
                smoothedProgressRate = smoothedProgressRate.map { $0 * 0.72 + rate * 0.28 } ?? rate
            }
        }
        lastProgressUpdateAt = now
        lastProgressFraction = fraction
    }

    func progressDetailText(fraction: Double) -> String {
        let clamped = min(max(fraction, 0), 1)
        let percentage = Int((clamped * 100).rounded())
        guard clamped < 1, let startedAt = progressStartedAt, Date().timeIntervalSince(startedAt) >= 1, let rate = smoothedProgressRate, rate > 0.0001 else {
            return "\(percentage)%"
        }
        let seconds = min((1 - clamped) / rate, 359_999)
        return "\(percentage)% • ≈ \(formatRemainingTime(seconds)) remaining"
    }

    func formatRemainingTime(_ seconds: TimeInterval) -> String {
        if seconds < 60 { return "\(max(1, Int(seconds.rounded()))) sec" }
        if seconds < 3_600 { return "\(Int(seconds / 60)) min \(Int(seconds) % 60) sec" }
        return "\(Int(seconds / 3_600)) hr \((Int(seconds) % 3_600) / 60) min"
    }

    // MARK: - Update (preferred for live progress)
    func update(text: String) {
        guard panel?.isVisible == true else { return }
        updateStatus(text)
    }
    // MARK: - Finish (Cancel → OK)
    func finish(success: Bool, message: String? = nil, autoClose: Bool = true, title: String? = nil) {
        if let title { titleLabel?.stringValue = title }
        if let msg = message {
            let lines = msg.components(separatedBy: .newlines)
            statusLabel?.stringValue = lines.first ?? ""
            for line in lines.dropFirst() where !line.isEmpty { appendLog(line) }
        } else {
            statusLabel?.stringValue =
                success
                ? "✅ Done — \(lineCount) item(s) processed"
                : "❌ Operation failed"
        }
        actionButton?.title = "OK"
        actionButton?.setAccessibilityLabel("Close operation window")
        actionButton?.isEnabled = true
        actionButton?.keyEquivalent = "\r"
        applyActionButtonStyle(.confirm)
        markOperationFinished()
        if success && progressIndicator?.isHidden == false {
            updateProgress(1)
        } else {
            hideProgress()
        }
        onCancel = nil
        if autoClose {
            startAutoCloseTimerIfNeeded()
        }
        log.debug("[ProgressPanel] \(#function) success=\(success) lines=\(lineCount)")
    }

    func finish(success: Bool, details: String?) {
        finish(success: success, message: details, autoClose: true)
    }

    // MARK: - Suspend for User Decision
    func suspendForUserDecision() {
        guard let panel, panel.isVisible else { return }
        panel.orderOut(nil)
    }

    // MARK: - Resume after User Decision
    func resumeAfterUserDecision() {
        guard let panel, panel.isVisible == false else { return }
        clampPanelToScreen()
        orderPanelAboveHost(panel)
        animatePanelIn(panel)
    }

    // MARK: - Hide
    func hideIfFinished() {
        guard !hasActiveOperation else { return }
        hide()
    }
    func hide() {
        hasActiveOperation = false
        guard let panel else { return }
        cancelAutoCloseTimer()
        presentationID = UUID()
        let closingID = presentationID
        onCancel = nil
        if framePersistenceTask != nil { persistFrameForCurrentOperation() }
        framePersistenceTask?.cancel()
        framePersistenceTask = nil
        guard panel.isVisible else {
            panel.orderOut(nil)
            removeEventMonitor()
            Self.backgroundWindows.removeValue(forKey: ObjectIdentifier(self))
            return
        }
        NSAnimationContext.runAnimationGroup(
            { ctx in
                ctx.duration = 0.12
                ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
                panel.animator().alphaValue = 0
            },
            completionHandler: {
                Task { @MainActor in
                    guard closingID == self.presentationID, self.panel === panel else { return }
                    panel.orderOut(nil)
                    self.removeEventMonitor()
                    Self.backgroundWindows.removeValue(forKey: ObjectIdentifier(self))
                }
            })
    }

}
