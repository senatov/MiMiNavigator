// DirectoryContextMenu.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 08.10.2025.
// Copyright © 2025-2026 Senatov. All rights reserved.
// Description: Context menu for directories - Finder-style layout

import AppKit
import FavoritesKit
import FileModelKit
import SwiftUI

/// Context menu for directory items.
/// Matches Finder's context menu structure for folders.
struct DirectoryContextMenu: View {
    let file: CustomFile
    let panelSide: FavPanelSide
    var compact = false
    let onAction: (DirectoryAction) -> Void
    @State private var userFavorites = UserFavoritesStore.shared

    var body: some View {
        menuButton(.open)
        if file.urlValue.isFileURL && file.urlValue.pathExtension.lowercased() == "app" {
            Menu(contextTitle: "Open With", systemImage: "arrow.up.right.square") {
                Button(contextTitle: "Show Package Contents in Finder", systemImage: "shippingbox") {
                    let url = file.urlValue.resolvingSymlinksInPath()
                    let contents = url.appendingPathComponent("Contents", isDirectory: true)
                    if FileManager.default.fileExists(atPath: contents.path) {
                        NSWorkspace.shared.activateFileViewerSelecting([contents])
                    } else if !NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: url.path) {
                        InAppNoticeCenter.shared.showError(title: "Cannot Show Package Contents", message: url.path)
                    }
                }
            }
        }
        menuButton(.openInNewTab)
        menuButton(.openOnOtherPanel)
        menuButton(.viewLister)
        Divider()
        moreFolderOperationsMenu
        Menu(contextTitle: "Open Location", systemImage: "mappin.and.ellipse") {
            menuButton(.openInFinder)
            menuButton(.openInTerminal)
        }
        favoritesToggleButton
        PanelShareMenu(url: file.urlValue, linksOnly: compact) { onAction(.share) }
        if !compact { menuButton(.getInfo) }
    }

    // MARK: - Add / Remove Favorites toggle

    @ViewBuilder
    private var favoritesToggleButton: some View {
        let isInFavorites = userFavorites.contains(url: file.urlValue)
        if isInFavorites {
            Button(role: .destructive) {
                userFavorites.remove(url: file.urlValue)
                log.info("[Favorites] directory removed via context menu: \(file.urlValue.path)")
            } label: {
                ContextMenuLabel("Remove from Favorites", systemImage: "star.slash.fill")
            }
        } else {
            menuButton(.addToFavorites)
        }
    }

    // MARK: - Menu Button Builder

    @ViewBuilder
    func menuButton(_ action: DirectoryAction) -> some View {
        Button {
            log.debug("[DirectoryContextMenu] tap action=\(action.rawValue) dir='\(file.nameStr)'")
            onAction(action)
        } label: {
            Label {
                HStack {
                    Text(action.title)
                    Spacer()
                    if let shortcut = shortcutHint(for: action) {
                        Text(shortcut)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } icon: {
                ContextMenuSymbol(name: action.systemImage)
            }
            .labelStyle(.titleAndIcon)
        }
        .disabled(isActionDisabled(action))
    }

    private func shortcutHint(for action: DirectoryAction) -> String? {
        if action == .rename {
            return HotKeyStore.shared.shortcutString(for: .renameFile)
        }
        return action.shortcutHint
    }

    // MARK: - Action State

    private func isActionDisabled(_ action: DirectoryAction) -> Bool {
        switch action {
            case .paste:
                let disabled = !ClipboardManager.shared.hasContent
                log.debug("[DirectoryContextMenu] paste availability dir='\(file.nameStr)' hasContent=\(!disabled)")
                return disabled
            default:
                return false
        }
    }

    @ViewBuilder
    private var moreFolderOperationsMenu: some View {
        Menu {
            operationButtons(separated: true)
        } label: {
            ContextMenuLabel("Folder Operations", systemImage: "folder.fill.badge.gearshape")
        }
        .modifierKeyAlternate(.option) {
            operationButtons(separated: false)
        }
        Menu(contextTitle: "More Actions", systemImage: "ellipsis.circle") {
            additionalActions
        }
        .modifierKeyAlternate(.option) { additionalActions }
    }

    // MARK: - Additional Actions
    @ViewBuilder
    private var additionalActions: some View {
        menuButton(.attributes)
    }

    // MARK: - Shared submenu and inline commands
    @ViewBuilder
    private func operationButtons(separated: Bool) -> some View {
        if !compact {
            menuButton(.cut)
            menuButton(.copy)
        }
        menuButton(.duplicate)
        if separated { Divider() }
        menuButton(.createLink)
        if !compact {
            if separated { Divider() }
            menuButton(.delete)
        }
    }
}
