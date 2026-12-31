// FileItemContextMenu.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Shared context-menu routing for a file-panel item.

import AppKit
import FileModelKit
import SwiftUI

// MARK: - File Item Context Menu
@MainActor
struct FileItemContextMenu: View {
    @Environment(AppState.self) private var appState
    let file: CustomFile
    let panelSide: FavPanelSide

    // MARK: - Accessibility and keyboard fallback
    var body: some View {
        FileMenuContent(file: file, panelSide: panelSide, state: appState)
    }
}

// MARK: - Menu Location
struct MenuLocation {
    let source: URL
    let destination: URL?
    let inArchive: Bool
    let local: Bool

    // MARK: - Capture panel paths
    @MainActor init(state: AppState, panel: FavPanelSide) {
        let other: FavPanelSide = panel == .left ? .right : .left
        source = state.url(for: panel)
        destination = state.archiveState(for: other).isInsideArchive ? nil : state.pathURL(for: other)
        inArchive = state.archiveState(for: panel).isInsideArchive
        local = source.isFileURL && !AppState.isRemotePath(source) && !inArchive
    }
}

// MARK: - Stable menu content
// PanelState is a value type. Ignore unrelated panel writes while AppKit tracks nested menus.
struct FileMenuContent: View {
    @Environment(AppState.self) private var appState
    let file: CustomFile
    let panelSide: FavPanelSide
    let files: [CustomFile]
    let location: MenuLocation
    let folders: [URL]
    let quickBar: Bool

    // MARK: - Capture action inputs once per opening
    init(file: CustomFile, panelSide: FavPanelSide, state: AppState) {
        self.file = file
        self.panelSide = panelSide
        files = state.filesForContextAction(clicked: file, on: panelSide)
        location = MenuLocation(state: state, panel: panelSide)
        quickBar = UserDefaults.standard.object(forKey: "menu.quickBar") as? Bool ?? true
        let excluded = Set(files.map(\.id))
        folders = location.local ? state.displayedFiles(for: panelSide).lazy
            .filter { $0.isDirectory && !$0.isParentEntry && !excluded.contains($0.id) }
            .prefix(20).map(\.urlValue) : []
    }

    // MARK: - Body
    // The type-specific menu comes first so every menu starts with Open,
    // matching Finder's frequency-based ordering; tool commands follow below.
    var body: some View {
        let localSelection = location.local && !file.isParentEntry && !files.isEmpty
            && files.allSatisfy { $0.urlValue.isFileURL && !$0.isParentEntry }
        let compact = quickBar && localSelection
        let operationsContext = makeOperationsContext()
        if compact {
            QuickFileActions(files: files, panel: panelSide)
            Divider()
        }
        if files.count > 1 {
            Text("\(files.count) items selected")
            Divider()
        }
        if files.count > 1 {
            MultiSelectionContextMenu(
                markedCount: files.count,
                panelSide: panelSide,
                compact: compact
            ) { action in
                log.debug("[ContextMenu] multi action=\(action.rawValue) panel=\(panelSide)")
                CntMenuCoord.shared.handleMultiSelectionAction(action, panel: panelSide, appState: appState, selection: files)
            }
            BatchMediaConversionMenu(files: files, appState: appState)
        } else if isDirectory {
            DirectoryContextMenu(file: file, panelSide: panelSide, compact: compact, operationsContext: operationsContext) { action in
                log.debug("[ContextMenu] directory action=\(action.rawValue) file='\(file.nameStr)' panel=\(panelSide)")
                CntMenuCoord.shared.handleDirectoryAction(action, for: file, panel: panelSide, appState: appState)
            }
        } else {
            FileContextMenu(file: file, panelSide: panelSide, compact: compact, operationsContext: operationsContext) { action in
                log.debug("[ContextMenu] file action=\(action.rawValue) file='\(file.nameStr)' panel=\(panelSide)")
                CntMenuCoord.shared.handleFileAction(action, for: file, panel: panelSide, appState: appState)
            }
        }
        if !compact && !file.isParentEntry {
            Divider()
            PanelItemCommands(files: files, clicked: file, panel: panelSide, location: location, folders: folders,
                              includesTransferCommands: operationsContext == nil)
        }
        if compact {
            Divider()
            PanelItemCommands(files: files, clicked: file, panel: panelSide, location: location, folders: folders, compact: true,
                              includesTransferCommands: operationsContext == nil)
        }
        if localSelection {
            ArchiveCommands(files: files, panel: panelSide, location: location, showsCreation: operationsContext == nil)
        } else if !file.isParentEntry && !files.isEmpty {
            Button(contextTitle: "Create Archive…", systemImage: "archivebox") {
                CntMenuCoord.shared.presentCompressDialog(for: files, panel: panelSide, appState: appState)
            }
        }
        if !location.inArchive && files.contains(where: PhotoMetadataUpdate.supports) {
            Button(contextTitle: "Apply Photo Metadata", systemImage: "calendar.badge.clock") {
                PhotoMetadataUpdate.shared.apply(to: files, on: panelSide, appState: appState)
            }
            .disabled(PhotoMetadataUpdate.shared.isRunning)
        }
    }

    // MARK: - Operations Context
    /// Single items get a per-type operations submenu: File, Directory or Link.
    private func makeOperationsContext() -> ItemOperationsContext? {
        guard files.count == 1, !file.isParentEntry else { return nil }
        let kind: ItemOperationsKind
        if file.isSymbolicLink || file.isAlias {
            kind = .link
        } else {
            kind = isDirectory ? .directory : .file
        }
        return ItemOperationsContext(files: files, location: location, folders: folders, kind: kind)
    }

    // MARK: - Directory Detection
    private var isDirectory: Bool {
        if file.isDirectory || file.isSymbolicDirectory { return true }
        var directoryFlag = ObjCBool(false)
        return FileManager.default.fileExists(atPath: file.urlValue.path, isDirectory: &directoryFlag)
            && directoryFlag.boolValue
    }
}
