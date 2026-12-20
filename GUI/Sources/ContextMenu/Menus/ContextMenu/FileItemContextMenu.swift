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
    @AppStorage("menu.quickBar") private var quickBar = true
    let file: CustomFile
    let panelSide: FavPanelSide
    var showsPhotoMetadataAction = true

    // MARK: - Body
    @ViewBuilder
    var body: some View {
        let files = appState.filesForContextAction(clicked: file, on: panelSide)
        let localSelection = !file.isParentEntry && !files.isEmpty && appState.url(for: panelSide).isFileURL
            && !appState.isRemotePanel(panelSide) && !appState.archiveState(for: panelSide).isInsideArchive
            && files.allSatisfy { $0.urlValue.isFileURL && !$0.isParentEntry }
        let compact = quickBar && localSelection
        if compact {
            QuickFileActions(files: files, panel: panelSide)
            Divider()
        }
        if files.count > 1 {
            Text("\(files.count) items selected")
            Divider()
        }
        if !compact && !file.isParentEntry {
            PanelItemCommands(files: files, clicked: file, panel: panelSide)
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
            DirectoryContextMenu(file: file, panelSide: panelSide, compact: compact) { action in
                log.debug("[ContextMenu] directory action=\(action.rawValue) file='\(file.nameStr)' panel=\(panelSide)")
                CntMenuCoord.shared.handleDirectoryAction(action, for: file, panel: panelSide, appState: appState)
            }
        } else {
            FileContextMenu(file: file, panelSide: panelSide, compact: compact) { action in
                log.debug("[ContextMenu] file action=\(action.rawValue) file='\(file.nameStr)' panel=\(panelSide)")
                CntMenuCoord.shared.handleFileAction(action, for: file, panel: panelSide, appState: appState)
            }
        }
        if compact {
            Divider()
            PanelItemCommands(files: files, clicked: file, panel: panelSide, compact: true)
        }
        if localSelection {
            ArchiveCommands(files: files, panel: panelSide, directory: appState.url(for: panelSide))
        } else if !file.isParentEntry && !files.isEmpty {
            Button(contextTitle: "Create Archive…", systemImage: "archivebox") {
                CntMenuCoord.shared.presentCompressDialog(for: files, panel: panelSide, appState: appState)
            }
        }
        if showsPhotoMetadataAction && !appState.archiveState(for: panelSide).isInsideArchive && files.contains(where: PhotoMetadataUpdate.supports) {
            Button(contextTitle: "Apply Photo Metadata", systemImage: "calendar.badge.clock") {
                PhotoMetadataUpdate.shared.apply(to: files, on: panelSide, appState: appState)
            }
            .disabled(PhotoMetadataUpdate.shared.isRunning)
        }
    }

    // MARK: - Directory Detection
    private var isDirectory: Bool {
        if file.isDirectory || file.isSymbolicDirectory { return true }
        var directoryFlag = ObjCBool(false)
        return FileManager.default.fileExists(atPath: file.urlValue.path, isDirectory: &directoryFlag)
            && directoryFlag.boolValue
    }
}
