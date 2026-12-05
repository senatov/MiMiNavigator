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
    var showsPhotoMetadataAction = false

    // MARK: - Body
    @ViewBuilder
    var body: some View {
        let optionHeld = NSEvent.modifierFlags.contains(.option)
        if shouldUseMultiSelectionMenu {
            MultiSelectionContextMenu(
                markedCount: appState.markedCount(for: panelSide),
                panelSide: panelSide,
                isOptionHeld: optionHeld
            ) { action in
                log.debug("[ContextMenu] multi action=\(action.rawValue) panel=\(panelSide)")
                CntMenuCoord.shared.handleMultiSelectionAction(action, panel: panelSide, appState: appState)
            }
            BatchMediaConversionMenu(files: appState.markedCustomFiles(for: panelSide), appState: appState)
        } else if isDirectory {
            DirectoryContextMenu(file: file, panelSide: panelSide, isOptionHeld: optionHeld) { action in
                log.debug("[ContextMenu] directory action=\(action.rawValue) file='\(file.nameStr)' panel=\(panelSide)")
                CntMenuCoord.shared.handleDirectoryAction(action, for: file, panel: panelSide, appState: appState)
            }
        } else {
            FileContextMenu(file: file, panelSide: panelSide, isOptionHeld: optionHeld) { action in
                log.debug("[ContextMenu] file action=\(action.rawValue) file='\(file.nameStr)' panel=\(panelSide)")
                CntMenuCoord.shared.handleFileAction(action, for: file, panel: panelSide, appState: appState)
            }
        }
        if showsPhotoMetadataAction && appState.filesForContextAction(clicked: file, on: panelSide).contains(where: PhotoMetadataUpdate.supports) {
            Button("Apply Photo Metadata", systemImage: "calendar.badge.clock") {
                let files = appState.filesForContextAction(clicked: file, on: panelSide)
                PhotoMetadataUpdate.shared.apply(to: files, on: panelSide, appState: appState)
            }
            .disabled(PhotoMetadataUpdate.shared.isRunning)
        }
    }

    // MARK: - Selection Routing
    private var shouldUseMultiSelectionMenu: Bool {
        appState.markedCount(for: panelSide) > 1 && appState.isMarked(file, on: panelSide)
    }

    // MARK: - Directory Detection
    private var isDirectory: Bool {
        if file.isDirectory || file.isSymbolicDirectory { return true }
        var directoryFlag = ObjCBool(false)
        return FileManager.default.fileExists(atPath: file.urlValue.path, isDirectory: &directoryFlag)
            && directoryFlag.boolValue
    }
}
