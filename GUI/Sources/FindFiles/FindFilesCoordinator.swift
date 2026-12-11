// FindFilesCoordinator.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 10.02.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Manages Find Files as a standalone NSPanel with persistent frame.

import AppKit
import FileModelKit
import SwiftUI

// MARK: - Find Files Coordinator
/// Manages the Find Files window lifecycle.
/// The window is a standalone panel (not an overlay), remembers its size and position,
/// and defaults to a reasonable size that doesn't cover the main window.
@MainActor
@Observable
final class FindFilesCoordinator {

    static let shared = FindFilesCoordinator()

    // MARK: - State
    private(set) var isVisible = false
    private var findWindow: NSWindow?
    private var resultsWindow: NSPanel?
    var sheetWindow: NSWindow? {
        if let resultsWindow, resultsWindow.isKeyWindow { return resultsWindow }
        return findWindow
    }
    private var viewModel: FindFilesViewModel?
    /// Reference to AppState for "Show in Panel" feature
    var appState: AppState?

    private let frameAutosaveName = "MiMiNavigator.FindFilesWindow"
    private let defaultWidth: CGFloat = 1128
    private let defaultHeight: CGFloat = 900

    private init() {}

    // MARK: - Toggle

    func toggle(searchPath: String, selectedFile: CustomFile? = nil, appState: AppState? = nil) {
        if let appState { self.appState = appState }
        open(searchPath: searchPath, selectedFile: selectedFile)
    }

    // MARK: - Open

    func open(searchPath: String, selectedFile: CustomFile? = nil) {
        // A toolbar action can run inside SwiftUI's update group for the main window.
        DispatchQueue.main.async { [self] in
            presentSearch(searchPath: searchPath, selectedFile: selectedFile)
        }
    }

    // MARK: - Present Search
    private func presentSearch(searchPath: String, selectedFile: CustomFile?) {
        viewModel?.savePreferences()
        WindowReplacement.close(resultsWindow)
        resultsWindow = nil
        WindowReplacement.close(findWindow)
        viewModel?.clearResults()
        findWindow = nil
        let viewModel = FindFilesViewModel()
        self.viewModel = viewModel
        viewModel.configure(searchPath: searchPath, selectedFile: selectedFile)
        log.debug(#function)
        let contentView = FindFilesWindowContent(viewModel: viewModel, appState: appState)
            .frame(minWidth: 680, minHeight: 580)
        let hostingController = NSHostingController(rootView: AnyView(contentView))
        let window = FindFilesPanel(
            contentRect: .zero,
            styleMask: [.titled, .closable, .resizable, .miniaturizable, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        window.onSelectAll = { [weak viewModel] in
            viewModel?.selectAllResults()
        }
        window.contentViewController = hostingController
        #if DEBUG
        WindowLifetimeDiagnostics.shared.trackModel(viewModel, for: window)
        #endif
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 680, height: 580)
        window.titlebarAppearsTransparent = false
        PanelTitleHelper.applyIconTitle(to: window, systemImage: "magnifyingglass", title: "Find Files")
        window.toolbarStyle = .unified
        window.animationBehavior = .utilityWindow
        window.isMovableByWindowBackground = false
        WindowPresentationPolicy.apply(.standalone, to: window)
        AuxiliaryWindowExpiry.shared.track(window) { [weak viewModel] in
            viewModel?.searchState == .searching
        }
        window.autorecalculatesKeyViewLoop = true

        AuxiliaryWindowFramePolicy.restoreOrCenter(
            window,
            autosaveName: frameAutosaveName,
            designedSize: NSSize(width: defaultWidth, height: defaultHeight)
        )
        shrinkPreviousDefaultFrame(window)
        window.delegate = FindFilesWindowDelegate.shared
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.recalculateKeyViewLoop()
        findWindow = window
        isVisible = true
        log.info("[FindFiles] Window opened number=\(window.windowNumber) key=\(window.isKeyWindow)")
    }

    // MARK: - Independent Results Window
    func showResultsWindow() {
        guard let viewModel else { return }
        if let resultsWindow {
            WindowPresentationPolicy.presentStandalone(resultsWindow)
            return
        }
        let window = FindFilesPanel(
            contentRect: NSRect(x: 0, y: 0, width: 1000, height: 500),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = NSHostingController(rootView: AnyView(FindFilesResultsView(viewModel: viewModel, appState: appState)))
        window.onSelectAll = { [weak viewModel] in viewModel?.selectAllResults() }
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 680, height: 260)
        window.title = "Find Files — Results"
        WindowPresentationPolicy.apply(.standalone, to: window)
        AuxiliaryWindowExpiry.shared.track(window) { [weak viewModel] in
            viewModel?.searchState == .searching
        }
        AuxiliaryWindowFramePolicy.restoreOrCenter(
            window,
            autosaveName: "MiMiNavigator.FindFilesResultsWindow",
            designedSize: NSSize(width: 1000, height: 500)
        )
        window.delegate = FindFilesWindowDelegate.shared
        resultsWindow = window
        WindowPresentationPolicy.presentStandalone(window)
    }

    // MARK: - Close

    func close() {
        findWindow?.makeFirstResponder(nil)
        findWindow?.close()
        isVisible = false
        log.info("[FindFiles] Window closed")
    }

    // MARK: - Notify Closed (called by delegate)

    func windowDidClose(_ closedWindow: NSWindow) {
        if resultsWindow === closedWindow {
            closedWindow.delegate = nil
            resultsWindow = nil
            return
        }
        guard findWindow === closedWindow else { return }
        WindowReplacement.close(resultsWindow)
        resultsWindow = nil
        viewModel?.savePreferences()
        viewModel?.clearResults()
        viewModel = nil
        closedWindow.delegate = nil
        findWindow = nil
        isVisible = false
    }

    // MARK: - Default Frame Calculation

    private func shrinkPreviousDefaultFrame(_ window: NSWindow) {
        var frame = window.frame
        guard abs(frame.width - 1128) < 10, abs(frame.height - 1230) < 10 else { return }
        frame.origin.y += frame.height - defaultHeight
        frame.size.height = defaultHeight
        window.setFrame(frame, display: true)
        AuxiliaryWindowFramePolicy.ensureVisible(window)
    }

    /// Computes initial frame: centered over main window
    private func computeDefaultFrame() -> NSRect {
        let size = NSSize(width: defaultWidth, height: defaultHeight)
        if let mainWindow = NSApp.mainWindow {
            let mf = mainWindow.frame
            let x = mf.midX - size.width / 2
            let y = mf.midY - size.height / 2
            return NSRect(origin: NSPoint(x: x, y: y), size: size)
        }
        if let screen = NSScreen.main {
            let sf = screen.visibleFrame
            return NSRect(origin: NSPoint(x: sf.midX - size.width / 2, y: sf.midY - size.height / 2), size: size)
        }
        return NSRect(origin: .zero, size: size)
    }
}

// MARK: - Find Files Panel
@MainActor
private final class FindFilesPanel: NSPanel {
    var onSelectAll: (() -> Void)?

    // MARK: - Close
    override func close() {
        makeFirstResponder(nil)
        if let host = contentViewController as? NSHostingController<AnyView> {
            // Retire the SwiftUI tree while the window can still process its view updates.
            host.rootView = AnyView(EmptyView())
            host.view.layoutSubtreeIfNeeded()
        }
        super.close()
        contentViewController = nil
        contentView = nil
    }

    // MARK: - Perform Key Equivalent
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .subtracting([.function, .numericPad])
        guard modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "a" else {
            return super.performKeyEquivalent(with: event)
        }
        if let responder = firstResponder, responder is NSTextView || responder is NSTextField {
            return super.performKeyEquivalent(with: event)
        }
        onSelectAll?()
        return true
    }
}

// MARK: - Window Delegate
/// Handles window close notification to update coordinator state
private final class FindFilesWindowDelegate: NSObject, NSWindowDelegate {
    @MainActor static let shared = FindFilesWindowDelegate()

    // MARK: - Window Focus
    func windowDidBecomeKey(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        log.debug("[FindFiles] window=\(window.windowNumber) became key")
    }

    // MARK: - Window Focus Loss
    func windowDidResignKey(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        log.debug("[FindFiles] window=\(window.windowNumber) resigned key")
    }

    // MARK: - Window Close
    func windowWillClose(_ notification: Notification) {
        guard let closedWindow = notification.object as? NSWindow else { return }
        Task { @MainActor in
            FindFilesCoordinator.shared.windowDidClose(closedWindow)
        }
    }
}
