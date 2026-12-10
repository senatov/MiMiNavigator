// AboutCoordinator.swift
// MiMiNavigator
//
// Copyright © 2024-2026 Senatov. All rights reserved.
// Description: Coordinator for About window — shows app info panel.

import AppKit
import SwiftUI


// MARK: - AboutCoordinator
@MainActor
final class AboutCoordinator: NSObject, NSWindowDelegate {
    static let shared = AboutCoordinator()

    private var panel: NSPanel?
    private let frameAutosaveName = "MiMiNavigator.AboutWindow"

    private override init() {
        super.init()
    }



    // MARK: - Show
    func showAbout() {
        WindowReplacement.close(panel)
        panel = nil
        let p = makePanel()
        WindowPresentationPolicy.presentStandalone(p)
        self.panel = p
        log.debug("[AboutCoordinator] panel shown")
    }

    // MARK: - Bring to Front
    func bringToFront() {
        guard let panel, panel.isVisible else { return }
        WindowPresentationPolicy.raiseStandalone(panel)
    }



    // MARK: - NSWindowDelegate
    func windowWillClose(_ notification: Notification) {
        panel = nil
        log.debug("[AboutCoordinator] panel closed, ref cleared")
    }



    // MARK: - Build Panel
    private func makePanel() -> NSPanel {
        let aboutView = AboutView(onClose: { [weak self] in
            self?.panel?.close()
        })
        let hostingView = NSHostingView(rootView: aboutView)

        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 580),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        p.title = "About MiMiNavigator"
        p.contentView = hostingView
        p.delegate = self
        p.isMovableByWindowBackground = true
        p.titlebarAppearsTransparent = true
        p.titleVisibility = .hidden
        p.backgroundColor = .windowBackgroundColor
        p.becomesKeyOnlyIfNeeded = false
        WindowPresentationPolicy.apply(.standalone, to: p)
        AuxiliaryWindowExpiry.shared.track(p)

        AuxiliaryWindowFramePolicy.restoreOrCenter(
            p,
            autosaveName: frameAutosaveName,
            designedSize: NSSize(width: 460, height: 580)
        )
        return p
    }
}



// MARK: - Global helper
@MainActor
func showAboutWindow() {
    AboutCoordinator.shared.showAbout()
}
