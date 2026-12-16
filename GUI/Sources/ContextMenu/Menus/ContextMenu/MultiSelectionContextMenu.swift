// MultiSelectionContextMenu.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Context menu for multiple selected files/directories

import SwiftUI
import FileModelKit

// MARK: - Multi Selection Context Menu
/// Context menu shown when multiple files are marked (selected).
/// Shows only actions that make sense for batch operations.
struct MultiSelectionContextMenu: View {
    let markedCount: Int
    let panelSide: FavPanelSide
    let isOptionHeld: Bool
    var compact = false
    let onAction: (MultiSelectionAction) -> Void

    @ViewBuilder
    private var moreSelectionOperationsMenu: some View {
        Menu {
            menuButton(.cut)
            menuButton(.copy)
            menuButton(.attributes)
            Divider()
            menuButton(.delete)
        } label: {
            ContextMenuLabel("File Operations", systemImage: "square.stack")
        }
    }

    var body: some View {
        if compact { menuButton(.attributes) } else { moreSelectionOperationsMenu }
        Divider()
        menuButton(.compress)
        if !compact { menuButton(.share) }
        Divider()
        Menu(contextTitle: "Open Location", systemImage: "mappin.and.ellipse") {
            menuButton(.revealInFinder)
            menuButton(.console)
        }
        if !compact {
            Divider()
            menuButton(.getInfo)
        }
    }

    // MARK: - Menu Button Builder

    @ViewBuilder
    private func menuButton(_ action: MultiSelectionAction) -> some View {
        Button {
            log.debug("[MultiSelectionContextMenu] tap action=\(action.rawValue) count=\(markedCount) optionHeld=\(isOptionHeld)")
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

    private func isActionDisabled(_: MultiSelectionAction) -> Bool { false }
}

// MARK: - Preview
#Preview {
    VStack {
        Text("Right-click for multi-selection menu")
    }
    .frame(width: 300, height: 200)
    .contextMenu {
        MultiSelectionContextMenu(
            markedCount: 5,
            panelSide: .left,
            isOptionHeld: false,
            onAction: { action in
                log.debug("Multi action: \(action)")
            }
        )
    }
}
