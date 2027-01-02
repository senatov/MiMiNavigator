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
    @Environment(AppState.self) private var state
    let file: CustomFile
    let panelSide: FavPanelSide
    var compact = false
    var operationsContext: ItemOperationsContext? = nil
    let onAction: (DirectoryAction) -> Void
    @State private var userFavorites = UserFavoritesStore.shared

    // MARK: - Body
    // Same canonical sections as FileContextMenu:
    // Open, File Operations, Location, Share, Properties.
    var body: some View {
        menuButton(.open)
        if file.urlValue.isFileURL && file.urlValue.pathExtension.lowercased() == "app" {
            Button(contextTitle: "Show Package Contents", systemImage: "shippingbox") {
                showPackageContents()
            }
        }
        menuButton(.openInNewTab)
        if operationsContext?.location.local == true {
            Button(contextTitle: "Open in Background Tab", systemImage: "plus.square.on.square") {
                _ = state.tabManager(for: panelSide).addTab(url: file.urlValue.resolvingSymlinksInPath(), activate: false)
            }.disabled(!state.tabManager(for: panelSide).canAddTab)
        }
        if operationsContext == nil { menuButton(.openOnOtherPanel) }
        menuButton(.viewLister)
        Divider()
        if let context = operationsContext {
            itemOperationsMenu(for: context)
        }
        operationButtons
        Menu(contextTitle: "Open Location", systemImage: "mappin.and.ellipse") {
            menuButton(.openInFinder)
            menuButton(.openInTerminal)
        }
        favoritesToggleButton
        PanelShareMenu(url: file.urlValue) { onAction(.share) }
        if !compact { menuButton(.getInfo) }
    }

    // MARK: - Item Operations Menu
    private func itemOperationsMenu(for context: ItemOperationsContext) -> ItemOperationsMenu {
        let aliasAction: (@MainActor () -> Void)?
        if context.kind == .link {
            aliasAction = nil
        } else {
            aliasAction = { onAction(.createLink) }
        }
        return ItemOperationsMenu(
            context: context,
            panel: panelSide,
            openOtherPanel: { onAction(.openOnOtherPanel) },
            duplicate: { onAction(.duplicate) },
            makeAlias: aliasAction
        )
    }

    // MARK: - Package Contents
    private func showPackageContents() {
        let url = file.urlValue.resolvingSymlinksInPath()
        let contents = url.appendingPathComponent("Contents", isDirectory: true)
        if FileManager.default.fileExists(atPath: contents.path) {
            NSWorkspace.shared.activateFileViewerSelecting([contents])
        } else if !NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: url.path) {
            InAppNoticeCenter.shared.showError(title: "Cannot Show Package Contents", message: url.path)
        }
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
                    if let shortcut = action.shortcutHint {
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
    }

    // MARK: - File Operations Section
    // Flat clipboard and destructive commands; transfer and creation commands
    // live in ItemOperationsMenu, with fallbacks when it is absent.
    @ViewBuilder
    private var operationButtons: some View {
        if !compact {
            menuButton(.cut)
            menuButton(.copy)
            if operationsContext?.location.local == true { PanelPasteCommand(panel: panelSide) }
        }
        if operationsContext == nil {
            menuButton(.duplicate)
            menuButton(.createLink)
        }
        if !compact {
            menuButton(.delete)
        }
    }
}
