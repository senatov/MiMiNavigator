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
    var localSelection = false
    let onAction: (MultiSelectionAction) -> Void

    // MARK: - Body
    // Canonical sections: File Operations, Location, Share, Properties.
    var body: some View {
        if !compact {
            menuButton(.cut)
            menuButton(.copy)
            if localSelection { PanelPasteCommand(panel: panelSide) }
            menuButton(.delete)
            Divider()
        }
        Menu(contextTitle: "Open Location", systemImage: "mappin.and.ellipse") {
            menuButton(.revealInFinder)
            menuButton(.console)
        }
        if !compact { menuButton(.share) }
        if !localSelection { menuButton(.attributes) }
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
