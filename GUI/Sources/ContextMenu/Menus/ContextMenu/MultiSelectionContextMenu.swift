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
    var compact = false
    let onAction: (MultiSelectionAction) -> Void

    @ViewBuilder
    private var moreSelectionOperationsMenu: some View {
        Menu {
            operationButtons(separated: true)
        } label: {
            ContextMenuLabel("File Operations", systemImage: "square.stack")
        }
        .modifierKeyAlternate(.option) {
            operationButtons(separated: false)
        }
    }

    // MARK: - Shared submenu and inline commands
    @ViewBuilder
    private func operationButtons(separated: Bool) -> some View {
        menuButton(.cut)
        menuButton(.copy)
        menuButton(.attributes)
        if separated { Divider() }
        menuButton(.delete)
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
    }

    // MARK: - Menu Button Builder

    @ViewBuilder
    private func menuButton(_ action: MultiSelectionAction) -> some View {
        Button {
            log.debug("[MultiSelectionContextMenu] tap action=\(action.rawValue) count=\(markedCount)")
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
            onAction: { action in
                log.debug("Multi action: \(action)")
            }
        )
    }
}
