// SettingsCoordinator.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 24.02.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Manages Settings as standalone floating NSPanel.
//   Same pattern as NetworkNeighborhoodCoordinator.
//   Opened via Files → Settings (⌘,)

import AppKit
import SwiftUI

// MARK: - SettingsCoordinator
@MainActor
@Observable
final class SettingsCoordinator {

    static let shared = SettingsCoordinator()

    private(set) var isVisible = false
    private var window: NSPanel?
    private var isClosing = false

    private let frameAutosaveName = "MiMiNavigator.SettingsWindow"
    private let defaultWidth: CGFloat = 720
    private let defaultHeight: CGFloat = 540

    private init() {}

    /// Section to select when window opens (nil = keep current)
    var pendingSection: SettingsSection?

    // MARK: - Toggle
    func toggle() {
        open()
    }

    /// Open Settings and navigate to a specific section
    func openOnSection(_ section: SettingsSection) {
        pendingSection = section
        open()
    }

    // MARK: - Open
    func open() {
        guard !isClosing else { return }
        WindowReplacement.close(window)
        window = nil
        let contentView = SettingsWindowView(onDismiss: { [weak self] in self?.close() })
            .frame(minWidth: 600, minHeight: 440)
        let panel = NSPanel(
            contentRect: .zero,
            styleMask: [.titled, .closable, .resizable, .miniaturizable, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        panel.contentView = NSHostingView(rootView: contentView)
        panel.isReleasedWhenClosed = false
        panel.minSize = NSSize(width: 600, height: 440)
        panel.titlebarAppearsTransparent = false
        PanelTitleHelper.applyIconTitle(to: panel, systemImage: "gearshape", title: "Settings")
        panel.toolbarStyle = .unified
        panel.animationBehavior = .utilityWindow
        panel.isMovableByWindowBackground = true
        WindowPresentationPolicy.apply(.standalone, to: panel)
        AuxiliaryWindowExpiry.shared.track(panel)
        panel.autorecalculatesKeyViewLoop = true

        AuxiliaryWindowFramePolicy.restoreOrCenter(
            panel,
            autosaveName: frameAutosaveName,
            designedSize: NSSize(width: defaultWidth, height: defaultHeight)
        )
        panel.delegate = SettingsWindowDelegate.shared
        log.debug(#function)
        WindowPresentationPolicy.presentStandalone(panel)
        panel.recalculateKeyViewLoop()
        window = panel
        isVisible = true
        log.info("[Settings] panel opened")
    }

    // MARK: - Close
    func close() {
        guard !isClosing else { return }
        guard let panel = window else {
            isVisible = false
            return
        }
        isClosing = true
        isVisible = false
        window = nil
        panel.close()
        log.info("[Settings] panel closed")
    }

    func windowDidClose() {
        isVisible = false
        window = nil
        isClosing = false
    }

    func bringToFront() {
        guard isVisible, !isClosing, let window else { return }
        WindowPresentationPolicy.raiseStandalone(window)
    }

    // MARK: - Default frame: centered over main window
    private func computeDefaultFrame() -> NSRect {
        let size = NSSize(width: defaultWidth, height: defaultHeight)
        if let main = NSApp.mainWindow {
            let mf = main.frame
            return NSRect(origin: NSPoint(x: mf.midX - size.width / 2, y: mf.midY - size.height / 2), size: size)
        }
        if let screen = NSScreen.main {
            let sf = screen.visibleFrame
            return NSRect(origin: NSPoint(x: sf.midX - size.width / 2, y: sf.midY - size.height / 2), size: size)
        }
        return NSRect(origin: .zero, size: size)
    }
}

// MARK: - NSWindowDelegate
@MainActor
private final class SettingsWindowDelegate: NSObject, NSWindowDelegate {
    @MainActor static let shared = SettingsWindowDelegate()

    func windowWillClose(_ notification: Notification) {
        SettingsCoordinator.shared.windowDidClose()
    }
}
