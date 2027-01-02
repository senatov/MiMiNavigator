// FileContextMenu+MenuItems.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 28.05.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Menu item builders for FileContextMenu.

import SwiftUI

// MARK: - Menu Items

extension FileContextMenu {
    // MARK: - File Operations Section
    // Flat clipboard and destructive commands. Transfer and creation commands
    // live in ItemOperationsMenu; the fallbacks apply when it is absent.
    @ViewBuilder
    var fileOperationsSection: some View {
        if !compact {
            menuButton(.cut)
            menuButton(.copy)
            if operationsContext?.location.local == true { PanelPasteCommand(panel: panelSide) }
        }
        if operationsContext == nil {
            menuButton(.duplicate)
            menuButton(.createLink)
        }
        if !compact { menuButton(.delete) }
    }

    @ViewBuilder
    var archiveSourceIndicator: some View {
        if file.isFromArchiveSearch, let archivePath = file.archiveSourcePath {
            Label {
                Text("In: \((archivePath as NSString).lastPathComponent)")
                    .foregroundStyle(.secondary)
            } icon: {
                ContextMenuSymbol(name: "archivebox")
            }
            .labelStyle(.titleAndIcon)
            .font(.caption)
        }
    }

    // MARK: - Menu Button
    @ViewBuilder
    func menuButton(_ action: FileAction) -> some View {
        Button(role: action == .delete ? .destructive : nil) {
            performAction(action)
        } label: {
            menuLabel(for: action)
        }
    }
}
