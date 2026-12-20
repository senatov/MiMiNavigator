// FileContextMenu+MenuItems.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 28.05.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Menu item builders for FileContextMenu.

import SwiftUI

// MARK: - Menu Items

extension FileContextMenu {
    // MARK: - File Operations Menu
    @ViewBuilder
    var moreFileOperationsMenu: some View {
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
        if !compact {
            menuButton(.cut)
            menuButton(.copy)
        }
        menuButton(.duplicate)
        if separated { Divider() }
        menuButton(.createLink)
        menuButton(.compress)
        menuButton(.attributes)
        if !compact {
            if separated { Divider() }
            menuButton(.delete)
        }
    }

    // MARK: - Archive Source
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
        .disabled(isActionDisabled(action))
    }
}
