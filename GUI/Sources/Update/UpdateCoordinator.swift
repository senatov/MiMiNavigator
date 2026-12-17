// UpdateCoordinator.swift
// MiMiNavigator
//
// Copyright © 2024-2026 Senatov. All rights reserved.
// Description: Coordinator for update check window.

import AppKit
import SwiftUI

// MARK: - UpdateCoordinator
@MainActor
final class UpdateCoordinator: NSObject, NSWindowDelegate {
    static let shared = UpdateCoordinator()

    private var panel: NSPanel?
    private var automaticCheckTask: Task<Void, Never>?
    private let frameAutosaveName = "MiMiNavigator.UpdateWindow"
    static let automaticCheckInterval: Duration = .seconds(2 * 60 * 60)
    private(set) var deferredUntilRelaunch = false
    private var manualCheckTask: Task<Void, Never>?
    private var presentation = 0
    
    private override init() { super.init() }

    // MARK: - Automatic Checks
    func startAutomaticChecks() {
        guard automaticCheckTask == nil, !deferredUntilRelaunch else { return }
        automaticCheckTask = Task {
            while !Task.isCancelled {
                await performAutomaticCheck()
                do { try await Task.sleep(for: Self.automaticCheckInterval) }
                catch { return }
            }
        }
        log.info("[Update] checking at launch and every two hours")
    }

    // MARK: - Stop Checks
    func stopChecks() {
        automaticCheckTask?.cancel()
        automaticCheckTask = nil
        manualCheckTask?.cancel()
        manualCheckTask = nil
    }

    // MARK: - Automatic Check
    private func performAutomaticCheck() async {
        let checker = UpdateChecker.shared
        guard panel == nil, !checker.isInstalling, !checker.isChecking, !deferredUntilRelaunch else { return }
        let previousPresentation = presentation
        await checker.checkForUpdates()
        guard !Task.isCancelled, presentation == previousPresentation, checker.updateAvailable else { return }
        showPanel(startCheck: false)
    }

    // MARK: - Manual Check
    func checkForUpdates() {
        if let panel {
            WindowPresentationPolicy.raiseStandalone(panel)
            return
        }
        showPanel(startCheck: true)
    }

    // MARK: - Refresh Visible Panel
    func refresh() {
        guard !UpdateChecker.shared.isChecking else { return }
        manualCheckTask?.cancel()
        manualCheckTask = Task {
            guard !Task.isCancelled else { return }
            await UpdateChecker.shared.checkForUpdates()
        }
    }

    // MARK: - Cancel the Preflight Check When the Panel Closes
    func installLatest() {
        let checker = UpdateChecker.shared
        guard panel != nil, checker.updateAvailable, !checker.isChecking, !checker.isInstalling else { return }
        manualCheckTask?.cancel()
        manualCheckTask = Task { await checker.installUpdate() }
    }

    // MARK: - Bring to Front
    func bringToFront() {
        guard let panel, panel.isVisible else { return }
        WindowPresentationPolicy.raiseStandalone(panel)
    }

    // MARK: - Present Update Panel
    func showPanel(startCheck: Bool) {
        guard panel == nil else { return }
        presentation += 1
        let updateView = UpdateView()
        let hostingView = NSHostingView(rootView: updateView)
        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 400),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        p.title = "Software Update"
        p.contentView = hostingView
        p.isMovableByWindowBackground = false
        p.backgroundColor = .windowBackgroundColor
        WindowPresentationPolicy.apply(.standalone, to: p)
        AuxiliaryWindowFramePolicy.restoreOrCenter(
            p,
            autosaveName: frameAutosaveName,
            designedSize: NSSize(width: 480, height: 400)
        )
        p.delegate = self
        self.panel = p
        WindowPresentationPolicy.presentStandalone(p)
        if startCheck { refresh() }
    }

    // MARK: - Close Panel
    func close() {
        panel?.performClose(nil)
    }

    // MARK: - Keep Installation Progress Visible
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        !UpdateChecker.shared.isInstalling
    }

    // MARK: - Defer Declined Updates for This Process
    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, closing === panel else { return }
        panel = nil
        manualCheckTask?.cancel()
        manualCheckTask = nil
        if UpdateChecker.shared.updateAvailable && !UpdateChecker.shared.isInstalling {
            deferredUntilRelaunch = true
            stopChecks()
            log.info("[Update] automatic prompts deferred until next launch")
        }
    }
}

// MARK: - Global helper
@MainActor
func showUpdateWindow() {
    UpdateCoordinator.shared.checkForUpdates()
}
