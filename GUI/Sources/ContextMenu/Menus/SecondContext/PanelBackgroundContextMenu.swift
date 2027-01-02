// PanelBackgroundContextMenu.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 04.02.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Context menu for empty panel area (Finder-style)

import SwiftUI
import FileModelKit
import FavoritesKit

/// Context menu shown when right-clicking on empty area of file panel
struct PanelBackgroundContextMenu: View {
    @Environment(AppState.self) private var state
    let panelSide: FavPanelSide
    let currentPath: URL
    let onAction: (PanelBackgroundAction) -> Void
    var canGoBack: Bool = false
    var canGoForward: Bool = false
    var hasMarkedDirectories: Bool = false
    var sortKey: SortKeysEnum = .name

    init(panelSide: FavPanelSide, currentPath: URL, canGoBack: Bool = false, canGoForward: Bool = false, hasMarkedDirectories: Bool = false, sortKey: SortKeysEnum = .name, onAction: @escaping (PanelBackgroundAction) -> Void) {
        self.panelSide = panelSide
        self.currentPath = currentPath
        self.canGoBack = canGoBack
        self.canGoForward = canGoForward
        self.hasMarkedDirectories = hasMarkedDirectories
        self.sortKey = sortKey
        self.onAction = onAction
    }

    // MARK: - Body
    // Sections: Create & Clipboard, Navigation, External, Cross-panel.
    @ViewBuilder
    var body: some View {
        menuButton(.newFolder)
        menuButton(.newFile)
        menuButton(.paste)
        PasteSpecialMenu(panel: panelSide, directory: currentPath)
        Divider()
        menuButton(.copyAsPathname)
        if currentPath.isFileURL && !state.isRemotePanel(panelSide) && !state.archiveState(for: panelSide).isInsideArchive {
            let favorites = UserFavoritesStore.shared
            let saved = favorites.contains(url: currentPath)
            Button(contextTitle: saved ? "Remove from Favorites" : "Add to Favorites", systemImage: saved ? "star.slash.fill" : "star.fill") {
                if saved { favorites.remove(url: currentPath) } else { favorites.add(url: currentPath) }
            }
        }
        menuButton(.openInFinder)
        menuButton(.openInTerminal)
        Divider()
        Picker(selection: Binding(
            get: { sortKey },
            set: { key in
                switch key {
                case .name: onAction(.sortByName)
                case .date: onAction(.sortByDate)
                case .size: onAction(.sortBySize)
                case .type: onAction(.sortByType)
                default: break
                }
            }
        )) {
            ContextMenuLabel("Name", systemImage: "textformat").tag(SortKeysEnum.name)
            ContextMenuLabel("Date", systemImage: "calendar").tag(SortKeysEnum.date)
            ContextMenuLabel("Size", systemImage: "externaldrive").tag(SortKeysEnum.size)
            ContextMenuLabel("Type", systemImage: "doc.on.doc").tag(SortKeysEnum.type)
        } label: {
            ContextMenuLabel("Sort By", systemImage: "arrow.up.arrow.down")
        }
        FolderTools(panel: panelSide, directory: currentPath)
        if currentPath.path != "/" || canGoBack || canGoForward {
            Menu(contextTitle: "Navigation", systemImage: "arrow.left.arrow.right") {
                if currentPath.path != "/" { menuButton(.goUp) }
                if canGoBack { menuButton(.goBack) }
                if canGoForward { menuButton(.goForward) }
            }
        }
        menuButton(.mirrorPath)
        if hasMarkedDirectories {
            menuButton(.openMarkedOnOtherPanel)
        }
        menuButton(.refresh)
    }
    
    // MARK: - Menu Button Builder
    
    @ViewBuilder
    private func menuButton(_ action: PanelBackgroundAction) -> some View {
        Button {
            log.debug("\(#function) action=\(action.rawValue) panel=\(panelSide) path='\(currentPath.lastPathComponent)'")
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
        .disabled(isActionDisabled(action))
    }
    
    // MARK: - Action State

    private func isActionDisabled(_ action: PanelBackgroundAction) -> Bool {
        switch action {
        case .paste:
            return !ClipboardManager.shared.hasContent
        default:
            return false
        }
    }
}

// MARK: - Preview
#Preview {
    VStack {
        Text("Right-click for panel menu")
    }
    .frame(width: 300, height: 200)
    .contextMenu {
        PanelBackgroundContextMenu(
            panelSide: .left,
            currentPath: URL(fileURLWithPath: "/Users"),
            onAction: { action in
                log.debug("Action: \(action)")
            }
        )
    }
}
