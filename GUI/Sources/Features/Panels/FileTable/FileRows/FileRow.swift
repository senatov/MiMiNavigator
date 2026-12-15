// FileRow.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 23.10.2024.
//  Copyright © 2024-2026 Senatov. All rights reserved.

import AppKit
import FileModelKit
import RenameKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Lightweight row view for file list with drag-drop support
@MainActor
struct FileRow: View, Equatable {
    let index: Int
    let file: CustomFile
    let isSelected: Bool
    let isMarked: Bool
    let panelSide: FavPanelSide
    let isActivePanel: Bool
    let themeVersion: Int
    let layout: ColumnLayoutModel
    let layoutVersion: Int
    let onSelect: (CustomFile) -> Void
    let onDoubleClick: (CustomFile) -> Void

    @Environment(\.panelSurfaceOpacity) private var surfaceOpacity
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppState.self) var appState
    @Environment(DragDropManager.self) var dragDropManager

    @State private var colorStore = ColorThemeStore.shared
    @State private var isDropTargeted: Bool = false
    @State private var isHoveringParentRow: Bool = false

    /// Shared formatter to avoid repeated ByteCountFormatter allocations during scrolling
    private static let sizeFormatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
        f.includesUnit = true
        // Avoid strings like "Zero KB" – use numeric form instead (e.g. "0 KB")
        f.allowsNonnumericFormatting = false
        return f
    }()
    /// Format size with consistent rules (avoid "0 KB")
    static func formatSize(_ size: Int64) -> String {
        // DirectorySizeService uses a negative sentinel for "unavailable".
        if size < 0 { return "—" }
        if size == 0 { return "0 B" }
        return sizeFormatter.string(fromByteCount: size)
    }
    // MARK: - Equatable optimization
    /// Prevent SwiftUI from re-rendering the row unless the visible state actually changed.
    nonisolated static func == (lhs: FileRow, rhs: FileRow) -> Bool {
        lhs.file.id == rhs.file.id && lhs.index == rhs.index
            && lhs.isSelected == rhs.isSelected && lhs.panelSide == rhs.panelSide
            && lhs.isMarked == rhs.isMarked
            && lhs.isActivePanel == rhs.isActivePanel
            && lhs.themeVersion == rhs.themeVersion
            && lhs.layoutVersion == rhs.layoutVersion
            && lhs.file.sizeVersion == rhs.file.sizeVersion
            && lhs.file.sizeInBytes == rhs.file.sizeInBytes
            && lhs.file.cachedDirectorySize == rhs.file.cachedDirectorySize
            && lhs.file.cachedShallowSize == rhs.file.cachedShallowSize
            && lhs.file.cachedChildCount == rhs.file.cachedChildCount
            && lhs.file.modifiedDate?.timeIntervalSince1970 == rhs.file.modifiedDate?.timeIntervalSince1970
            && FileRowMetadataFingerprint(file: lhs.file) == FileRowMetadataFingerprint(file: rhs.file)
    }

    var isParentEntry: Bool {
        if ParentDirectoryEntry.isParentEntry(file) { return true }
        return file.nameStr == ".."
    }

    private var isValidDropTarget: Bool {
        file.isDirectory || file.isSymbolicDirectory
    }

    var body: some View {
        if isParentEntry {
            parentRowView()
        } else {
            normalRowView()
                .zIndex(isDropTargetActive ? 1 : 0)
        }
    }

    private var stableRowContent: some View {
        StableKeyView(
            file.id.hashValue
                ^ file.sizeVersion.hashValue
                ^ file.sizeInBytes.hashValue
                ^ (file.cachedDirectorySize ?? Int64.min).hashValue
                ^ (file.cachedShallowSize ?? Int64.min).hashValue
                ^ (file.cachedChildCount ?? Int.min).hashValue
                ^ Int(file.modifiedDate?.timeIntervalSince1970 ?? 0).hashValue
                ^ FileRowMetadataFingerprint(file: file).hashValue
                ^ themeVersion.hashValue
        ) {
            rowContent
        }
    }

    // MARK: - Row Surface
    private var rowVisualContent: some View {
        // Icon and text padding can exceed the row height. Size both backgrounds from the final row.
        stableRowContent
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .frame(height: FilePanelStyle.rowHeight)
            .background {
                if isDropTargetActive { RaisedDropSurface() }
            }
            .background { zebraBackground }
            .transaction(value: isDropTargetActive) { transaction in
                // The rows stack disables layout animations. Animate only the target's appearance.
                transaction.animation = reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.82)
            }
    }

    // MARK: - Extracted Views
    @ViewBuilder
    private var zebraBackground: some View {
        if isSelected && !isDropTargetActive {
            Color.clear
                .allowsHitTesting(false)
        } else if isParentEntry {
            parentRowBackground
        } else {
            standardRowBackground
        }
    }

    private var parentRowBackground: some View {
        Color(nsColor: .systemGray)
            .opacity(0.13)
            .allowsHitTesting(false)
    }

    private var standardRowBackground: some View {
        let isOdd = index % 2 == 1
        let color: Color =
            isActivePanel
            ? (isOdd ? DesignTokens.zebraActiveOdd : DesignTokens.zebraActiveEven)
            : (isOdd ? DesignTokens.zebraInactiveOdd : DesignTokens.zebraInactiveEven)

        return color.opacity(surfaceOpacity).allowsHitTesting(false)
    }

    private var isDropTargetActive: Bool {
        guard isValidDropTarget else { return false }
        guard let target = dragDropManager.dropTarget else { return isDropTargeted }
        guard target.side == panelSide, target.kind == .directory else { return false }
        return target.url == (appState.remoteURL(for: file.pathStr, on: panelSide) ?? file.urlValue)
    }

    // MARK: - Event Handlers
    private func handleDoubleClick() {
        log.debug("[FileRow] double-click on '\(file.nameStr)' isDir=\(file.isDirectory)")
        onDoubleClick(file)
    }

    private func handleDropTargeting(_ targeted: Bool) {
        guard isValidDropTarget else { return }
        isDropTargeted = targeted
    }

    // MARK: - Handle drop on this row (directory)
    private func handleDrop(_ droppedFiles: [CustomFile]) -> Bool {
        guard isValidDropTarget else {
            log.warning("[FileRow] drop rejected: invalid target")
            return false
        }
        guard !droppedFiles.isEmpty else {
            log.warning("[FileRow] drop rejected: empty payload")
            return false
        }
        let destination = appState.remoteURL(for: file.pathStr, on: panelSide) ?? file.urlValue
        return dragDropManager.prepareTransfer(files: droppedFiles, to: destination, from: dragDropManager.dragSourcePanelSide)
    }

    // MARK: - Row content — driven by ColumnLayoutModel
    @ViewBuilder
    private var rowContent: some View {
        if isParentEntry {
            parentEntryContent()
        } else {
            normalRowContent()
        }
    }

    // MARK: - Parent entry renderer ("..")
    @ViewBuilder
    private func parentEntryContent() -> some View {
        FileRowView(
            file: file,
            isSelected: isSelected,
            isActivePanel: isActivePanel,
            isMarked: isMarked
        )
        .frame(minWidth: 60, maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 2)
        .padding(.horizontal, 4)
    }

    // MARK: - Normal file row renderer
    @ViewBuilder
    private func normalRowContent() -> some View {
        HStack(alignment: .center, spacing: 0) {
            nameColumnView()
            FileRowMetadataColumnsView(
                file: file,
                layout: layout,
                isParentEntry: isParentEntry,
                colorStore: colorStore,
                showSizeInKB: appState.showSizeInKB
            )
        }
    }

    // MARK: - Name column
    private var isInlineRenaming: Bool {
        InlineRenameCommitter.isActive(file: file, panel: panelSide, appState: appState)
    }

    @ViewBuilder
    private func nameColumnView() -> some View {
        if isInlineRenaming {
            InlineRenameField(
                text: Bindable(appState.inlineRename).editedName,
                originalName: appState.inlineRename.originalName,
                nameWidth: layout.nameWidth,
                preservesExtension: !file.isDirectory,
                onCommit: { commitInlineRename() },
                onCancel: { appState.inlineRename.cancel() }
            )
            .frame(width: layout.nameWidth, alignment: .leading)
            .padding(.vertical, 2)
            .padding(.horizontal, 4)
        } else {
            FileRowView(
                file: file,
                isSelected: isSelected,
                isActivePanel: isActivePanel,
                isMarked: isMarked,
                isDropTarget: isDropTargetActive
            )
            .frame(width: layout.nameWidth, alignment: .leading)
            .clipped()
            .padding(.vertical, 2)
            .padding(.horizontal, 4)
        }
    }

    private func commitInlineRename() {
        InlineRenameCommitter.commit(file: file, panel: panelSide, appState: appState)
    }

    // MARK: - Parent Row View
    private func parentRowView() -> some View {
        rowVisualContent
            .background(parentRowHoverBackground)
            .contentShape(Rectangle())
            .onHover(perform: handleParentHover)
            .onTapGesture(count: 2) { handleDoubleClick() }
            .animation(.spring(response: 0.35, dampingFraction: 0.70), value: isHoveringParentRow)
            .animation(nil, value: isSelected)
    }

    private var parentRowHoverBackground: Color {
        isHoveringParentRow
            ? Color.accentColor.opacity(0.08)
            : Color.clear
    }

    private func handleParentHover(_ hovering: Bool) {
        withAnimation(.spring(response: 0.30, dampingFraction: 0.75, blendDuration: 0.1)) {
            isHoveringParentRow = hovering
        }
        hovering
            ? NSCursor.pointingHand.set()
            : NSCursor.arrow.set()
    }

    // MARK: - Normal Row View
    private func normalRowView() -> some View {
        rowVisualContent
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { handleDoubleClick() }
            .animation(nil, value: isSelected)
            .contextMenu {
                FileItemContextMenu(file: file, panelSide: panelSide)
            }
            .modifier(
                DropTargetModifier(
                    isValidTarget: isValidDropTarget,
                    onDrop: handleDrop,
                    onTargetChange: handleDropTargeting
                )
            )
            .task(id: file.id) {
                guard file.isDirectory else { return }
                await runDirectorySizeTask()
            }
    }
}

// MARK: - Raised Drop Surface
private struct RaisedDropSurface: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        shape.fill(Color(nsColor: .controlBackgroundColor))
            .overlay {
                shape.fill(LinearGradient(
                    colors: [Color.accentColor.opacity(0.10), Color.accentColor.opacity(0.24)],
                    startPoint: .top, endPoint: .bottom
                ))
            }
            .overlay { shape.strokeBorder(Color.accentColor.opacity(0.9), lineWidth: 1) }
            .frame(height: FilePanelStyle.rowHeight + 4)
            .padding(.horizontal, 1)
            .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
            .transition(.scale(scale: 0.98).combined(with: .opacity))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
