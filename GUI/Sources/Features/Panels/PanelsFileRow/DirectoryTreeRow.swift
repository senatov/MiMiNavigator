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
    let isEmptyDirectory: Bool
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
            nameCell
            ForEach(layout.fixedColumns.indices, id: \.self) { index in
                let spec = layout.fixedColumns[index]
                dividerSpacer
                fixedCell(spec)
            }
        }
        .frame(height: FilePanelStyle.rowHeight)
        .background(rowBackground)
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: onDoubleClick)
        .simultaneousGesture(TapGesture(count: 1).onEnded { handleSingleClick() })
        .contextMenu {
            FileItemContextMenu(file: file, panelSide: panelSide)
        }
        .modifier(dropModifier)
        .onDrag {
            dragDropManager.startDrag(files: [file], from: panelSide, appState: appState)
            return NSItemProvider(object: file.urlValue as NSURL)
        }
    }

    // MARK: - Cells
    private var nameCell: some View {
        HStack(spacing: 4) {
            Color.clear.frame(width: CGFloat(depth) * 16)
            disclosureControl
            Image(nsImage: NSWorkspace.shared.icon(forFile: file.urlValue.path))
                .resizable()
                .frame(width: FilePanelStyle.iconSize, height: FilePanelStyle.iconSize)
                .opacity(isEmptyDirectory ? 0.55 : 1)
            nameView
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .frame(width: layout.nameWidth, alignment: .leading)
        .clipped()
    }

    // MARK: - Name View
    @ViewBuilder
    private var nameView: some View {
        if InlineRenameCommitter.isActive(file: file, panel: panelSide, appState: appState) {
            InlineRenameField(
                text: Bindable(appState.inlineRename).editedName,
                originalName: appState.inlineRename.originalName,
                nameWidth: inlineRenameWidth,
                preservesExtension: !isDirectory,
                onCommit: { commitInlineRename() },
                onCancel: { appState.inlineRename.cancel() }
            )
        } else {
            Text(file.nameStr)
                .font(.system(size: 13))
                .lineLimit(1)
                .truncationMode(.middle)
                .foregroundStyle(nameForegroundStyle)
        }
    }

    // MARK: - Inline Rename Width
    private var inlineRenameWidth: CGFloat {
        max(0, layout.nameWidth - CGFloat(depth) * 16 - 32 - FilePanelStyle.iconSize)
    }

    // MARK: - Commit Inline Rename
    private func commitInlineRename() {
        InlineRenameCommitter.commit(file: file, panel: panelSide, appState: appState)
    }

    @ViewBuilder
    private var disclosureControl: some View {
        if isLoadingSubtree {
            ProgressView()
                .controlSize(.mini)
                .scaleEffect(0.55)
                .frame(width: 12, height: 16)
        } else {
            Button(action: handleDisclosureClick) {
                Image(systemName: disclosureIcon)
                    .font(.system(size: 9, weight: .medium))
                    .frame(width: 12, height: 16)
                    .contentShape(Rectangle())
                    .opacity(disclosureOpacity)
            }
            .buttonStyle(.plain)
            .disabled(!isDirectory || isEmptyDirectory)
            .opacity(isDirectory ? 1 : 0)
        }
    }

    private func fixedCell(_ spec: ColumnSpec) -> some View {
        Text(text(for: spec.id))
            .font(spec.id == .permissions ? .system(size: 11, design: .monospaced) : .system(size: 12))
            .lineLimit(1)
            .truncationMode(.tail)
            .foregroundStyle(Color(nsColor: .secondaryLabelColor))
            .frame(width: spec.width, alignment: spec.id.alignment)
            .clipped()
    }

    private var dividerSpacer: some View {
        Color.clear
            .frame(width: 14)
            .allowsHitTesting(false)
    }

    // MARK: - State
    private var isDirectory: Bool {
        isExpandableDirectory
    }

    private var disclosureIcon: String {
        isExpanded ? "chevron.down" : "chevron.right"
    }

    private var disclosureOpacity: Double {
        guard isDirectory else { return 0 }
        return isEmptyDirectory ? 0.25 : 1
    }

    private var nameForegroundStyle: Color {
        if isEmptyDirectory {
            return Color(nsColor: .secondaryLabelColor).opacity(0.62)
        }
        return Color(nsColor: .labelColor)
    }

    private var rowBackground: some View {
        Group {
            if isSelected {
                Color.accentColor.opacity(0.22)
            } else if isMarked {
                Color.accentColor.opacity(0.12)
            } else if isDropTargeted {
                Color.accentColor.opacity(0.14)
            } else {
                Color.clear
            }
        }
    }

    private var dropModifier: DropTargetModifier {
        DropTargetModifier(
            isValidTarget: isDirectory,
            isDropTargeted: $isDropTargeted,
            onDrop: onDrop,
            onTargetChange: { isDropTargeted = $0 }
        )
    }

    private func text(for col: ColumnID) -> String {
        switch col {
        case .name: return file.nameStr
        case .dateModified: return PanelMetadataFormatter.date(file.modifiedDate, format: preferences.snapshot.dateFormat)
        case .size:
            if file.isDirectory && file.cachedDirectorySize == nil && file.cachedShallowSize == nil { return "—" }
            return PanelMetadataFormatter.size(file.displaySize, format: preferences.snapshot.sizeFormat, alwaysKB: preferences.snapshot.showSizeInKB)
        case .kind: return file.kindFormatted
        case .permissions: return file.permissionsFormatted
        case .owner: return file.ownerFormatted
        case .childCount: return file.childCountFormatted
        case .dateCreated: return PanelMetadataFormatter.date(file.creationDate, format: preferences.snapshot.dateFormat)
        case .dateLastOpened: return PanelMetadataFormatter.date(file.lastOpenedDate, format: preferences.snapshot.dateFormat)
        case .dateAdded: return PanelMetadataFormatter.date(file.dateAdded, format: preferences.snapshot.dateFormat)
        case .group: return file.groupNameFormatted
        case .finderVersion: return file.finderVersion
        case .finderComment: return file.finderComment
        case .finderTags: return file.finderTagsFormatted
        }
    }

    private func handleSingleClick() {
        onSelect()
        let modifiers = currentClickModifiers()
        appState.handleClickWithModifiers(on: file, modifiers: modifiers)
        if modifiers == .none, isDirectory {
            onToggle()
        }
    }

    private func handleDisclosureClick() {
        guard isDirectory, !isEmptyDirectory else { return }
        onToggleSubtree()
    }

    private func currentClickModifiers() -> ClickModifiers {
        guard let flags = NSApp.currentEvent?.modifierFlags.intersection(.deviceIndependentFlagsMask) else {
            return .none
        }
        if flags.contains(.command) { return .command }
        if flags.contains(.shift) { return .shift }
        return .none
    }

}
