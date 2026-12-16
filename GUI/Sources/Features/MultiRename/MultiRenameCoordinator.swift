// MultiRenameCoordinator.swift
// MiMiNavigator

import AppKit
import FileModelKit
import SwiftUI

// MARK: - Multi Rename Coordinator

@MainActor
@Observable
final class MultiRenameCoordinator {
    static let shared = MultiRenameCoordinator()
    private(set) var isVisible = false
    private var window: NSWindow?
    private var viewModel = MultiRenameViewModel()
    private let frameAutosaveName = "MiMiNavigator.MultiRenameWindow"
    private init() {}

    func toggle(panel: FavPanelSide, appState: AppState) {
        open(panel: panel, appState: appState)
    }

    func open(panel: FavPanelSide, appState: AppState, selection: [CustomFile]? = nil, selectionOnly: Bool = false) {
        WindowReplacement.close(window)
        window = nil
        viewModel = MultiRenameViewModel()
        let allFiles = appState.displayedFiles(for: panel).filter { !$0.isParentEntry }
        let selectedFiles = (selection ?? appState.filesForOperation(on: panel)).filter { !$0.isParentEntry }
        let allSources = allFiles.map { MultiRenameSource(url: $0.urlValue, isDirectory: $0.isDirectory) }
        let selectedSources = selectedFiles.map { MultiRenameSource(url: $0.urlValue, isDirectory: $0.isDirectory) }
        viewModel.configure(allSources: selectionOnly ? selectedSources : allSources, selectedSources: selectedSources, panel: panel, appState: appState)
        let hostingView = NSHostingView(rootView: MultiRenameWindowContent(viewModel: viewModel).frame(minWidth: 680, minHeight: 520))
        let panelWindow = NSPanel(contentRect: .zero, styleMask: [.titled, .closable, .resizable, .miniaturizable, .utilityWindow], backing: .buffered, defer: false)
        panelWindow.contentView = hostingView
        panelWindow.isReleasedWhenClosed = false
        panelWindow.minSize = NSSize(width: 680, height: 520)
        panelWindow.titlebarAppearsTransparent = false
        PanelTitleHelper.applyIconTitle(to: panelWindow, systemImage: "text.line.2.summary", title: "Multi-Rename Tool")
        panelWindow.toolbarStyle = .unified
        panelWindow.animationBehavior = .utilityWindow
        WindowPresentationPolicy.apply(.standalone, to: panelWindow)
        panelWindow.autorecalculatesKeyViewLoop = true
        AuxiliaryWindowFramePolicy.restoreOrCenter(
            panelWindow,
            autosaveName: frameAutosaveName,
            designedSize: panelWindow.frame.size
        )
        panelWindow.delegate = MultiRenameWindowDelegate.shared
        WindowPresentationPolicy.presentStandalone(panelWindow)
        panelWindow.recalculateKeyViewLoop()
        window = panelWindow
        isVisible = true
        log.info("[MultiRename] window opened with \(allSources.count) items")
    }

    func close() {
        window?.makeFirstResponder(nil)
        window?.close()
        isVisible = false
    }

    func bringToFront() {
        guard isVisible, let panel = window as? NSPanel else { return }
        WindowPresentationPolicy.raiseStandalone(panel)
    }

    func windowDidClose(_ closedWindow: NSWindow) {
        guard window === closedWindow else { return }
        closedWindow.contentView = nil
        closedWindow.delegate = nil
        window = nil
        isVisible = false
    }
}

// MARK: - Multi Rename Window Delegate

private final class MultiRenameWindowDelegate: NSObject, NSWindowDelegate {
    @MainActor static let shared = MultiRenameWindowDelegate()
    func windowWillClose(_ notification: Notification) {
        guard let closedWindow = notification.object as? NSWindow else { return }
        Task { @MainActor in MultiRenameCoordinator.shared.windowDidClose(closedWindow) }
    }
}
