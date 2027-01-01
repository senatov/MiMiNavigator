// ProgressPanel+Frame.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 28.05.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: ProgressPanel frame persistence, placement, and auto-close timer.

import AppKit

// MARK: - Frame

extension ProgressPanel {
    // MARK: - Center in Main Window
    func centerInMainWindow() {
        guard let panel else { return }
        if let mainFrame = hostWindowFrame() {
            let x = mainFrame.midX - panel.frame.width / 2
            let y = mainFrame.midY - panel.frame.height / 2
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        } else {
            panel.center()
        }
    }

    // MARK: - Restore Frame
    func restoreFrameForCurrentOperation() {
        guard let panel else { return }
        screenConfigurationAtPresentation = AuxiliaryWindowFramePolicy.screenConfiguration()
        isApplyingProgrammaticFrame = true
        defer { isApplyingProgrammaticFrame = false }
        let saved = appearance.frame(for: operationKey).flatMap { shouldRestoreFrame($0) ? $0 : nil }
        let width = max(panel.minSize.width, saved.map { CGFloat($0.width) } ?? appearance.panelWidth)
        let height = max(panel.minSize.height, saved.map { CGFloat($0.height) } ?? appearance.panelHeight)
        panel.setFrame(NSRect(origin: panel.frame.origin, size: NSSize(width: width, height: height)), display: false)
        if let saved {
            restoreOrigin(for: saved)
        } else {
            centerInMainWindow()
        }
        clampPanelToScreen()
    }

    // MARK: - Restore Origin
    /// Absolute origins keep the panel independent from subsequent host moves.
    /// Legacy relative origins are converted once using the current host frame.
    func restoreOrigin(for saved: ProgressPanelFrame) {
        guard let panel else { return }
        if let x = saved.absoluteX, let y = saved.absoluteY {
            panel.setFrameOrigin(NSPoint(x: x, y: y))
            return
        }
        guard let x = saved.relativeX, let y = saved.relativeY, let hostFrame = hostWindowFrame() else {
            centerInMainWindow()
            return
        }
        let origin = NSPoint(x: hostFrame.minX + CGFloat(x), y: hostFrame.minY + CGFloat(y))
        panel.setFrameOrigin(origin)
        let migrated = ProgressPanelFrame(
            absoluteX: Double(origin.x),
            absoluteY: Double(origin.y),
            width: saved.width,
            height: saved.height,
            lineCount: saved.lineCount,
            screenConfiguration: saved.screenConfiguration
        )
        appearance.updateFrame(migrated, for: operationKey)
    }

    // MARK: - Persist Frame
    func persistFrameForCurrentOperation() {
        guard let panel else { return }
        let frame = panel.frame
        let stored = ProgressPanelFrame(
            absoluteX: Double(frame.minX),
            absoluteY: Double(frame.minY),
            width: Double(frame.width),
            height: Double(frame.height),
            lineCount: lineCount,
            screenConfiguration: screenConfigurationAtPresentation
        )
        appearance.updateFrame(stored, for: operationKey)
    }

    // MARK: - Schedule Frame Persistence
    func scheduleFramePersistence() {
        framePersistenceTask?.cancel()
        framePersistenceTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled, !isApplyingProgrammaticFrame else { return }
            persistFrameForCurrentOperation()
            framePersistenceTask = nil
        }
    }

    // MARK: - Auto Close
    func startAutoCloseTimerIfNeeded(seconds overrideSeconds: Double? = nil) {
        guard isFinished else { return }
        guard appearance.autoCloseEnabled else {
            log.debug("[ProgressPanel] auto-close skipped: preference disabled")
            return
        }
        guard !autoCloseSuppressedByUser else {
            log.debug("[ProgressPanel] auto-close skipped: user interacted")
            return
        }
        cancelAutoCloseTimer()
        autoCloseGeneration += 1
        let generation = autoCloseGeneration
        let seconds = overrideSeconds ?? appearance.autoCloseSeconds
        let tenths = Int((seconds * 10).rounded())
        guard tenths > 0 else { return }
        log.debug("[ProgressPanel] auto-close started seconds=\(seconds) generation=\(generation)")
        autoCloseTask = Task { @MainActor in
            for remainingTenths in stride(from: tenths, through: 1, by: -1) {
                guard generation == autoCloseGeneration, !autoCloseSuppressedByUser else { return }
                actionButton?.title = "OK (\(formatAutoCloseSeconds(remainingTenths)))"
                applyActionButtonStyle(.confirm)
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled, generation == autoCloseGeneration, !autoCloseSuppressedByUser else { return }
            }
            guard generation == autoCloseGeneration, !autoCloseSuppressedByUser else { return }
            actionButton?.title = "OK"
            applyActionButtonStyle(.confirm)
            log.debug("[ProgressPanel] auto-close elapsed generation=\(generation)")
            hide()
        }
    }

    // MARK: - Format Auto Close Seconds
    func formatAutoCloseSeconds(_ tenths: Int) -> String {
        String(format: "%.1f", Double(tenths) / 10)
    }

    // MARK: - Cancel Auto Close
    func cancelAutoCloseTimer() {
        let hadTask = autoCloseTask != nil
        autoCloseGeneration += 1
        autoCloseTask?.cancel()
        autoCloseTask = nil
        if actionButton?.title.hasPrefix("OK (") == true {
            actionButton?.title = "OK"
            applyActionButtonStyle(.confirm)
        }
        if hadTask {
            log.debug("[ProgressPanel] auto-close cancelled")
        }
    }

    // MARK: - Register User Interaction
    func registerUserInteraction(source: String) {
        guard panel?.isVisible == true, autoCloseTask != nil else { return }
        let shouldLog = !autoCloseSuppressedByUser || autoCloseTask != nil
        autoCloseSuppressedByUser = true
        cancelAutoCloseTimer()
        if shouldLog {
            log.debug("[ProgressPanel] user interaction source=\(source)")
        }
    }

    // MARK: - Clamp Panel
    func clampPanelToScreen() {
        guard let panel else { return }
        AuxiliaryWindowFramePolicy.ensureVisible(panel, preferredScreen: presentationHostWindow?.screen)
    }

    // MARK: - Abbreviate Path
    func abbreviatePath(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }

    // MARK: - Helpers
    func shouldRestoreFrame(_ saved: ProgressPanelFrame) -> Bool {
        var values = [saved.width, saved.height]
        if let x = saved.absoluteX, let y = saved.absoluteY {
            values.append(contentsOf: [x, y])
        } else if let x = saved.relativeX, let y = saved.relativeY {
            values.append(contentsOf: [x, y])
        } else {
            return false
        }
        guard values.allSatisfy(\.isFinite) else { return false }
        guard saved.screenConfiguration == AuxiliaryWindowFramePolicy.screenConfiguration() else { return false }
        guard saved.width >= Double(ProgressPanelAppearance.defaultMinWidth) else { return false }
        return saved.height >= Double(Layout.minimumPanelHeight)
    }

    func hostWindowFrame() -> NSRect? {
        if let presentationHostWindow, presentationHostWindow.isVisible { return presentationHostWindow.frame }
        if let mainWindow = NSApp.mainWindow, mainWindow !== panel { return mainWindow.frame }
        if let keyWindow = NSApp.keyWindow, keyWindow !== panel, !(keyWindow is NSPanel) { return keyWindow.frame }
        return NSApp.windows.first { $0 !== panel && !($0 is NSPanel) && $0.isVisible }?.frame
    }

    // MARK: - Presentation Host
    func currentPresentationHostWindow() -> NSWindow? {
        if let keyWindow = NSApp.keyWindow, keyWindow !== panel { return keyWindow }
        if let mainWindow = NSApp.mainWindow, mainWindow !== panel { return mainWindow }
        return NSApp.windows.first { $0 !== panel && $0.isVisible }
    }

    func normalizedOperationKey(_ rawValue: String) -> String {
        let lowered = rawValue.lowercased()
        if lowered.contains("copy") { return "copy" }
        if lowered.contains("move") { return "move" }
        if lowered.contains("delete") || lowered.contains("delet") || lowered.contains("trash") { return "delete" }
        if lowered.contains("upload") || lowered.contains("⬆") { return "upload" }
        if lowered.contains("download") || lowered.contains("⬇") { return "download" }
        if lowered.contains("pack") { return "pack" }
        if lowered.contains("extract") { return "extract" }
        if lowered.contains("connect") || lowered.contains("disconnect") { return "connection" }
        if lowered.contains("convert") { return "convert" }
        if lowered.contains("find") || lowered.contains("search") { return "search" }
        let allowed = lowered.map { $0.isLetter || $0.isNumber ? $0 : "-" }
        return String(allowed).split(separator: "-").joined(separator: "-")
    }

}
