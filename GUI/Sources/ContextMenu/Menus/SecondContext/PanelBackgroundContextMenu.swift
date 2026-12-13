// PanelBackgroundContextMenu.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 04.02.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Context menu for empty panel area (Finder-style)

import SwiftUI
import FileModelKit

/// Context menu shown when right-clicking on empty area of file panel
struct PanelBackgroundContextMenu: View {
    let panelSide: FavPanelSide
    let currentPath: URL
    let onAction: (PanelBackgroundAction) -> Void
    var canGoBack: Bool = false
    var canGoForward: Bool = false
    var hasMarkedDirectories: Bool = false
    var isOptionHeld: Bool = false
    var sortKey: SortKeysEnum = .name
    
    init(panelSide: FavPanelSide, currentPath: URL, canGoBack: Bool = false, canGoForward: Bool = false, hasMarkedDirectories: Bool = false, isOptionHeld: Bool = false, sortKey: SortKeysEnum = .name, onAction: @escaping (PanelBackgroundAction) -> Void) {
        self.panelSide = panelSide
        self.currentPath = currentPath
        self.canGoBack = canGoBack
        self.canGoForward = canGoForward
        self.hasMarkedDirectories = hasMarkedDirectories
        self.isOptionHeld = isOptionHeld
        self.sortKey = sortKey
        self.onAction = onAction
    }
    
    var body: some View {
        Group {
            // ═══════════════════════════════════════════
            // SECTION 0: Creation submenu (always visible)
            // ═══════════════════════════════════════════
            backgroundCreationMenu
            
            Divider()
            
            // ═══════════════════════════════════════════
            // SECTION 1: Navigation
            // ═══════════════════════════════════════════
            menuButton(.goUp)
            menuButton(.goBack)
            menuButton(.goForward)
            menuButton(.refresh)
            
            Divider()
            
            // ═══════════════════════════════════════════
            // SECTION 2: Clipboard
            // ═══════════════════════════════════════════
            menuButton(.paste)
            PasteSpecialMenu(panel: panelSide, directory: currentPath)
            menuButton(.copyAsPathname)
            
            Divider()
            
            // ═══════════════════════════════════════════
            // SECTION 3: Sort submenu
            // ═══════════════════════════════════════════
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
            
            Divider()
            
            // ═══════════════════════════════════════════
            // SECTION 4: Open in external apps
            // ═══════════════════════════════════════════
            menuButton(.openInFinder)
            menuButton(.console)
            
            Divider()
            
            // ═══════════════════════════════════════════
            // SECTION 5: Cross-panel
            // ═══════════════════════════════════════════
            menuButton(.mirrorPath)
            if hasMarkedDirectories {
                menuButton(.openMarkedOnOtherPanel)
            }
        }
    }
    
    // MARK: - Creation Submenu
    
    @ViewBuilder
    private var backgroundCreationMenu: some View {
        Menu {
            menuButton(.newFolder)
            menuButton(.newFile)
        } label: {
            ContextMenuLabel("Create New", systemImage: "plus.square.on.square")
        }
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
        case .goUp:
            // Disable if already at root
            return currentPath.path == "/"
        case .goBack:
            return !canGoBack
        case .goForward:
            return !canGoForward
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
            isOptionHeld: false,
            onAction: { action in
                log.debug("Action: \(action)")
            }
        )
    }
}
