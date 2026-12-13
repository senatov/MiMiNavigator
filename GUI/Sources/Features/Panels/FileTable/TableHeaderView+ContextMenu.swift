// TableHeaderView+ContextMenu.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Column visibility, presets, auto-fit, and reset menu for table headers.

import SwiftUI

// MARK: - Column Context Menu
extension TableHeaderView {
    @ViewBuilder
    var columnToggleMenu: some View {
        Picker(selection: Binding<ColumnLayoutPreset?>(
            get: { ColumnLayoutPreset.allCases.first { layout.configuredVisibleColumns.map(\.id) == $0.columns } },
            set: { if let preset = $0 { applyColumnPreset(preset) } }
        )) {
            ForEach(ColumnLayoutPreset.allCases) { preset in
                ContextMenuLabel(preset.rawValue, systemImage: preset.systemImage).tag(Optional(preset))
            }
        } label: {
            ContextMenuLabel("Column Preset", systemImage: "tablecells")
        }
        Divider()
        ForEach(layout.columns) { spec in
            if !spec.id.isRequired {
                Toggle(isOn: Binding(
                    get: { layout.columns.first(where: { $0.id == spec.id })?.isVisible ?? false },
                    set: { newValue in
                        let current = layout.columns.first(where: { $0.id == spec.id })?.isVisible ?? false
                        if newValue != current {
                            layout.toggle(spec.id)
                            if newValue, spec.id.needsFinderMetadata {
                                Task { await appState.refreshFiles(for: panelSide, force: true) }
                            }
                        }
                    }
                )) {
                    ContextMenuLabel(spec.id.title, systemImage: spec.id.menuSymbol)
                }
            }
        }
        Divider()
        Toggle(isOn: Binding(
            get: { UserPreferences.shared.snapshot.autoFitColumnsOnNavigate },
            set: { appState.autoFitColumnsOnNavigate = $0 }
        )) {
            ContextMenuLabel("Auto Fit All Columns", systemImage: "arrow.left.and.right.text.vertical")
        }
        Divider()
        Button { layout.restoreDefaults() } label: { ContextMenuLabel("Reset Column Layout", systemImage: "arrow.counterclockwise") }
    }

    // MARK: - Preset
    private func applyColumnPreset(_ preset: ColumnLayoutPreset) {
        layout.applyPreset(preset)
        if layout.visibleColumns.contains(where: { $0.id.needsFinderMetadata }) {
            Task { await appState.refreshFiles(for: panelSide, force: true) }
        }
    }

}

// MARK: - Column Menu Symbols
private extension ColumnID {
    var menuSymbol: String {
        switch self {
        case .name: "textformat"
        case .dateModified: "calendar"
        case .dateCreated: "calendar.badge.plus"
        case .dateLastOpened: "clock"
        case .dateAdded: "calendar.badge.clock"
        case .size: "externaldrive"
        case .kind: "doc"
        case .finderVersion: "number.square"
        case .finderComment: "text.bubble"
        case .finderTags: "tag"
        case .permissions, .owner, .childCount, .group: icon ?? "rectangle.split.3x1"
        }
    }
}
