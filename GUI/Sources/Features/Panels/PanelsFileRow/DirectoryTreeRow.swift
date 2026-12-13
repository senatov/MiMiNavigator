// DirectoryTreeRow.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Single row used by DirectoryTreeView.

import AppKit
import FileModelKit
import RenameKit
import SwiftUI

// MARK: - Directory Tree Row
struct DirectoryTreeRow: View {
    @State private var preferences = UserPreferences.shared
    @Environment(AppState.self) private var appState
    @Environment(DragDropManager.self) private var dragDropManager
    let file: CustomFile
    let depth: Int
    let isExpanded: Bool
    let isSelected: Bool
    let isMarked: Bool
    let readError: String?
    let isEmpty: Bool
    let isExpandableDirectory: Bool
    let isLoadingSubtree: Bool
    let panelSide: FavPanelSide
    @Bindable var layout: ColumnLayoutModel
    let onToggle: () -> Void
    let onToggleSubtree: () -> Void
    let onSelect: () -> Void
    let onDoubleClick: () -> Void
    let onDrop: ([CustomFile]) -> Bool
    @State private var isDropTargeted = false

    // MARK: - Body
    var body: some View {
        HStack(spacing: 0) {
            disclosure
                .frame(width: 20, height: FilePanelStyle.rowHeight)
                .padding(.leading, indent)
            HStack(spacing: 0) {
                nameView
                    .frame(width: nameWidth, alignment: .leading)
                    .clipped()
                    .padding(.horizontal, 4)
                FileRowMetadataColumnsView(file: file, layout: layout, isParentEntry: file.isParentEntry,
                                           colorStore: colors, showSizeInKB: preferences.snapshot.showSizeInKB)
            }
            .frame(height: FilePanelStyle.rowHeight)
            .contentShape(Rectangle())
            .onTapGesture(count: 2, perform: onDoubleClick)
            .simultaneousGesture(TapGesture().onEnded { handleSingleClick() })
        }
        .frame(height: FilePanelStyle.rowHeight)
        .background(rowBackground)
        .contentShape(Rectangle())
        .contextMenu {
            FileItemContextMenu(file: file, panelSide: panelSide)
        }
        .modifier(dropModifier)
        .onDrag {
            dragDropManager.startDrag(files: [file], from: panelSide, appState: appState)
            return NSItemProvider(object: file.urlValue as NSURL)
        }
    }

    private let colors = ColorThemeStore.shared
    private var isDirectory: Bool { isExpandableDirectory }
    private var indent: CGFloat {
        min(CGFloat(depth) * 16, max(0, layout.nameWidth - FilePanelStyle.iconSize - 72))
    }
    private var nameWidth: CGFloat { max(0, layout.nameWidth - indent - 20) }

    // MARK: - Name View
    @ViewBuilder
    private var nameView: some View {
        if InlineRenameCommitter.isActive(file: file, panel: panelSide, appState: appState) {
            InlineRenameField(
                text: Bindable(appState.inlineRename).editedName,
                originalName: appState.inlineRename.originalName,
                nameWidth: nameWidth,
                preservesExtension: !isDirectory,
                onCommit: { commitInlineRename() },
                onCancel: { appState.inlineRename.cancel() }
            )
        } else {
            FileRowView(file: file, isSelected: isSelected, isActivePanel: appState.focusedPanel == panelSide, isMarked: isMarked)
                .help(readError ?? file.nameStr)
        }
    }

    // MARK: - Commit Rename
    private func commitInlineRename() {
        InlineRenameCommitter.commit(file: file, panel: panelSide, appState: appState)
    }

    // MARK: - Disclosure
    @ViewBuilder
    private var disclosure: some View {
        if isLoadingSubtree {
            ProgressView().controlSize(.mini)
        } else if isDirectory {
            Button {
                onSelect()
                if NSEvent.modifierFlags.contains(.option) { onToggleSubtree() } else { onToggle() }
            } label: {
                Image(systemName: readError == nil ? (isExpanded ? "chevron.down" : "chevron.right") : "exclamationmark.triangle")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 20, height: FilePanelStyle.rowHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(isEmpty ? 0.45 : 1)
            .accessibilityLabel(isExpanded ? "Collapse \(file.nameStr)" : "Expand \(file.nameStr)")
            .help(readError ?? (isEmpty ? "This folder is empty. Click to refresh." : "Click to toggle the folder. Option-click to toggle its subtree."))
        } else {
            Color.clear
        }
    }

    // MARK: - Selection
    @ViewBuilder
    private var rowBackground: some View {
        let theme = colors.activeTheme
        if isDropTargeted {
            Color.accentColor.opacity(0.14)
        } else if isSelected {
            let active = appState.focusedPanel == panelSide
            Rectangle()
                .fill(active ? theme.selectionActive : theme.selectionInactive)
                .overlay(Rectangle().strokeBorder(theme.selectionBorder.opacity(active ? 1 : 0.4), lineWidth: theme.selectionLineWidth))
        }
    }

    private var dropModifier: DropTargetModifier {
        DropTargetModifier(
            isValidTarget: file.isDirectory || file.isSymbolicDirectory,
            isDropTargeted: $isDropTargeted,
            onDrop: onDrop,
            onTargetChange: { isDropTargeted = $0 }
        )
    }

    // MARK: - Select Row
    private func handleSingleClick() {
        onSelect()
        appState.handleClickWithModifiers(on: file, modifiers: currentClickModifiers())
    }

    // MARK: - Click Modifiers
    private func currentClickModifiers() -> ClickModifiers {
        guard let flags = NSApp.currentEvent?.modifierFlags.intersection(.deviceIndependentFlagsMask) else {
            return .none
        }
        if flags.contains(.command) { return .command }
        if flags.contains(.shift) { return .shift }
        return .none
    }

}
