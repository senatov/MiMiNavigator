// FileTableRowsView.swift
// MiMiNavigator — Renders LazyVStack of file rows with optimized re-rendering.

import FileModelKit
import SwiftUI

struct FileTableRowsView: View {

    static let topInset: CGFloat = 2

    private enum SelectionOverlayMetrics {
        static let cornerRadius: CGFloat = 6
        static let horizontalInset: CGFloat = 1
        static let fillTopInset: CGFloat = 1
        static let fillBottomInset: CGFloat = 1
        static let borderTopInset: CGFloat = 1
        static let borderBottomInset: CGFloat = 1
    }

    private struct SelectionOverlayLayout {
        let yOffset: CGFloat
        let visibleHeight: CGFloat

        init(rowYOffset: CGFloat, rowHeight: CGFloat, topInset: CGFloat, bottomInset: CGFloat) {
            self.yOffset = rowYOffset + topInset
            self.visibleHeight = max(0, rowHeight - topInset - bottomInset)
        }
    }

    @Environment(AppState.self) private var appState
    @Environment(\.displayScale) private var displayScale
    private var onePixel: CGFloat { 1.0 / displayScale }
    @AppStorage("panel.systemAccent") private var useSystemAccent = false
    @State private var colorStore = ColorThemeStore.shared

    let rows: [CustomFile]
    let firstRow: Int
    let trailingRows: Int
    let isVirtualized: Bool
    let selectedDisplayIndex: Int?
    @Binding var selectedID: CustomFile.ID?
    let panelSide: FavPanelSide
    let layout: ColumnLayoutModel
    let onSelect: (CustomFile) -> Void
    let onDoubleClick: (CustomFile) -> Void

    private var currentSelectedID: CustomFile.ID? {
        selectedID
    }

    private var isActivePanel: Bool {
        appState.focusedPanel == panelSide
    }

    private var themeVersion: Int {
        colorStore.themeVersion
    }

    private var selectedRowYOffset: CGFloat? {
        guard let selectedDisplayIndex else { return nil }
        return Self.topInset
            + CGFloat(selectedDisplayIndex) * FilePanelStyle.rowHeight
    }

    private var selectedRowHeight: CGFloat? {
        guard selectedDisplayIndex != nil else { return nil }
        return FilePanelStyle.rowHeight
    }

    private var selectionFillLayout: SelectionOverlayLayout? {
        guard let selectedRowYOffset, let selectedRowHeight else { return nil }
        return SelectionOverlayLayout(
            rowYOffset: selectedRowYOffset,
            rowHeight: selectedRowHeight,
            topInset: SelectionOverlayMetrics.fillTopInset,
            bottomInset: SelectionOverlayMetrics.fillBottomInset
        )
    }

    private var selectionBorderLayout: SelectionOverlayLayout? {
        guard let selectedRowYOffset, let selectedRowHeight else { return nil }
        return SelectionOverlayLayout(
            rowYOffset: selectedRowYOffset,
            rowHeight: selectedRowHeight,
            topInset: SelectionOverlayMetrics.borderTopInset,
            bottomInset: SelectionOverlayMetrics.borderBottomInset
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            rowsLayer
            bottomBreathingSpace
        }
    }

    // MARK: - View Sections

    private var rowsLayer: some View {
        ZStack(alignment: .topLeading) {
            // The selected row is transparent until a raised drop target covers it.
            selectionFillOverlay
            selectionBorderOverlay
            rowsStack
        }
    }

    @ViewBuilder
    private var rowsStack: some View {
        if !isVirtualized {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, file in
                    sizeAwareRow(index: index, file: file)
                }
            }
            .padding(.top, Self.topInset)
            .transaction { $0.disablesAnimations = true }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Color.clear.frame(height: CGFloat(firstRow) * FilePanelStyle.rowHeight)
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, file in
                    sizeAwareRow(index: firstRow + index, file: file)
                }
                Color.clear.frame(height: CGFloat(trailingRows) * FilePanelStyle.rowHeight)
            }
            .padding(.top, Self.topInset)
            .transaction { $0.disablesAnimations = true }
        }
    }

    @ViewBuilder
    private var selectionFillOverlay: some View {
        if let layout = selectionFillLayout {
            RoundedRectangle(cornerRadius: SelectionOverlayMetrics.cornerRadius, style: .continuous)
                .fill(isActivePanel ? colorStore.activeTheme.selectionActive : colorStore.activeTheme.selectionInactive)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: layout.visibleHeight)
                .padding(.horizontal, SelectionOverlayMetrics.horizontalInset)
                .offset(y: layout.yOffset)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var selectionBorderOverlay: some View {
        if let layout = selectionBorderLayout {
            RoundedRectangle(cornerRadius: SelectionOverlayMetrics.cornerRadius, style: .continuous)
                .strokeBorder(selectionBorderColor, lineWidth: selectionBorderLineWidth)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: layout.visibleHeight)
                .padding(.horizontal, SelectionOverlayMetrics.horizontalInset)
                .offset(y: layout.yOffset)
                .allowsHitTesting(false)
        }
    }

    private var selectionBorderColor: Color {
        let base = colorStore.activeTheme.selectionBorder
        if !isActivePanel { return colorStore.activeTheme.inactiveCursorBorder ?? base.opacity(0.5) }
        return useSystemAccent ? Color(nsColor: .controlAccentColor) : base
    }

    private var selectionBorderLineWidth: CGFloat {
        max(onePixel, colorStore.activeTheme.selectionLineWidth)
    }

    private var bottomBreathingSpace: some View {
        Color.clear.frame(height: onePixel)
    }

    @ViewBuilder
    private func sizeAwareRow(index: Int, file: CustomFile) -> some View {
        let isSelected = file.id == currentSelectedID
        let isMarked = appState.isMarked(file, on: panelSide)
        let directorySizeRevision = appState.directorySizeRevisions.value(for: file.pathStr)

        SizeAwareRow(
            model: ObjectIdentifier(file),
            index: index,
            isSelected: isSelected,
            isMarked: isMarked,
            layoutVersion: layout.layoutVersion,
            directorySizeRevision: directorySizeRevision,
            sizeVersion: file.sizeVersion,
            byteSize: file.sizeInBytes,
            modifiedTimestamp: file.modifiedDate?.timeIntervalSince1970 ?? 0,
            isParent: false,
            isActivePanel: isActivePanel,
            themeVersion: themeVersion
        ) {
            FileRow(
                index: index,
                file: file,
                isSelected: isSelected,
                isMarked: isMarked,
                panelSide: panelSide,
                isActivePanel: isActivePanel,
                themeVersion: themeVersion,
                layout: layout,
                layoutVersion: layout.layoutVersion,
                directorySizeRevision: directorySizeRevision,
                onSelect: onSelect,
                onDoubleClick: onDoubleClick
            )
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - SizeAwareRow

/// Lightweight row wrapper to avoid full list re-rendering.
/// Uses `sizeVersion` to refresh size column updates while keeping SwiftUI diffs cheap.
struct SizeAwareRow<Content: View>: View, Equatable {
    let model: ObjectIdentifier
    let index: Int
    let isSelected: Bool
    let isMarked: Bool
    let layoutVersion: Int
    let directorySizeRevision: Int
    let sizeVersion: Int
    let byteSize: Int64
    let modifiedTimestamp: TimeInterval
    let isParent: Bool
    let isActivePanel: Bool
    let themeVersion: Int
    @ViewBuilder let content: () -> Content
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.model == rhs.model
            && lhs.index == rhs.index
            && lhs.isSelected == rhs.isSelected
            && lhs.isMarked == rhs.isMarked
            && lhs.layoutVersion == rhs.layoutVersion
            && lhs.directorySizeRevision == rhs.directorySizeRevision
            && lhs.sizeVersion == rhs.sizeVersion
            && lhs.byteSize == rhs.byteSize
            && lhs.modifiedTimestamp == rhs.modifiedTimestamp
            && lhs.isParent == rhs.isParent
            && lhs.isActivePanel == rhs.isActivePanel
            && lhs.themeVersion == rhs.themeVersion
    }
    var body: some View {
        content()
    }
}
