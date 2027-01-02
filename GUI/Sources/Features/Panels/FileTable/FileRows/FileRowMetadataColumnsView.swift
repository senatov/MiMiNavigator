// FileRowMetadataColumnsView.swift
// MiMiNavigator — Renders metadata columns (non-name) in file rows.
// Width driven by ColumnLayoutModel for pixel-perfect header alignment.

import FileModelKit
import SwiftUI

struct FileRowMetadataColumnsView: View {
    @State private var preferences = UserPreferences.shared
    @Environment(AppState.self) private var appState
    let file: CustomFile
    let layout: ColumnLayoutModel
    let isParentEntry: Bool
    let colorStore: ColorThemeStore
    let showSizeInKB: Bool

    var body: some View {
        let formatIdentity = "\(preferences.snapshot.sizeFormat ?? "system")-\(preferences.snapshot.dateFormat)-\(showSizeInKB)"
        let sizeState = appState.directorySizeRevisions.isCalculating(for: file) ? "-calculating" : ""
        ForEach(layout.fixedColumns) { spec in
            let calculationIdentity = spec.id == .size ? sizeState : ""
            dividerSpacer
            metadataCell(for: spec)
                .id("\(spec.id)-\(formatIdentity)\(calculationIdentity)")
        }
    }

    // MARK: - Divider Spacer

    private var dividerSpacer: some View {
        Rectangle()
            .fill(colorStore.activeTheme.columnDividerColor.opacity(0.58))
            .frame(width: 0.5)
            .frame(width: ColumnAutoFitMetrics.dividerWidth)
            .allowsHitTesting(false)
    }

    // MARK: - Cell

    @ViewBuilder
    private func metadataCell(for spec: ColumnSpec) -> some View {
        if spec.id == .size, appState.directorySizeRevisions.isCalculating(for: file) {
            GradientProgressView(.indeterminate(detail: L10n.Progress.calculatingSize), compact: true)
                .frame(width: max(0, spec.width - 8), height: 12)
                .padding(.horizontal, 4)
                .frame(width: spec.width, height: FilePanelStyle.rowHeight)
                .clipped()
        } else if spec.id.hasCustomView {
            // Kind & Permissions use SwiftUI views with icons — can't render in Canvas.
            // Standard truncation + clipped is acceptable for these short values.
            HStack(spacing: 0) {
                if spec.id.alignment == .trailing { Spacer(minLength: 0) }
                cellContent(for: spec.id)
                    .font(cellFont(for: spec.id))
                    .foregroundStyle(cellColor(for: spec.id))
                    .lineLimit(1)
                if spec.id.alignment == .leading { Spacer(minLength: 0) }
            }
            .padding(.leading, spec.id.contentPadding.leading)
            .padding(.trailing, spec.id.contentPadding.trailing)
            .frame(width: spec.width)
            .clipped()
        } else {
            // Canvas renders text via Core Graphics — no "…" truncation,
            // hard clip at canvas bounds. One draw call per cell, zero SwiftUI layout overhead.
            // Re-renders automatically when spec.width changes (Canvas is frame-dependent).
            Canvas { context, size in
                let text = cellText(for: spec.id)
                let resolved = context.resolve(
                    Text(text)
                        .font(cellFont(for: spec.id))
                        .foregroundStyle(cellColor(for: spec.id))
                )
                let textSize = resolved.measure(in: size)
                let x: CGFloat
                switch spec.id.alignment {
                case .trailing:
                    x = size.width - spec.id.contentPadding.trailing - textSize.width
                case .center:
                    x = (size.width - textSize.width) / 2
                default:
                    x = spec.id.contentPadding.leading
                }
                let y = (size.height - textSize.height) / 2
                context.draw(resolved, in: CGRect(x: x, y: y, width: textSize.width, height: textSize.height))
            }
            .frame(width: spec.width, height: FilePanelStyle.rowHeight)
        }
    }

    // MARK: - Cell Text (plain string for Canvas rendering)

    private func cellText(for column: ColumnID) -> String {
        switch column {
        case .dateModified: dateText(file.modifiedDate)
        case .size: sizeText
        case .kind: file.kindFormatted
        case .permissions: file.permissionsFormatted
        case .owner: file.ownerFormatted
        case .childCount: file.childCountFormatted
        case .dateCreated: dateText(file.creationDate)
        case .dateLastOpened: dateText(file.lastOpenedDate)
        case .dateAdded: dateText(file.dateAdded)
        case .group: file.groupNameFormatted
        case .finderVersion: file.finderVersion
        case .finderComment: file.finderComment
        case .finderTags: file.finderTagsFormatted
        case .name: ""
        }
    }

    // MARK: - Cell Content (SwiftUI views — kept for backward compat, not used by Canvas)

    @ViewBuilder
    private func cellContent(for column: ColumnID) -> some View {
        switch column {
        case .dateModified: Text(dateText(file.modifiedDate))
        case .size: Text(sizeText)
        case .kind: KindCell(file: file)
        case .permissions: PermissionsCell(permissions: file.permissionsFormatted)
        case .owner: Text(file.ownerFormatted)
        case .childCount: Text(file.childCountFormatted)
        case .dateCreated: Text(dateText(file.creationDate))
        case .dateLastOpened: Text(dateText(file.lastOpenedDate))
        case .dateAdded: Text(dateText(file.dateAdded))
        case .group: Text(file.groupNameFormatted)
        case .finderVersion: Text(file.finderVersion)
        case .finderComment: Text(file.finderComment)
        case .finderTags: Text(file.finderTagsFormatted)
        case .name: EmptyView()
        }
    }

    // MARK: - Size Text
    private var sizeText: String {
        if file.isDirectory && file.cachedDirectorySize == nil && file.cachedShallowSize == nil { return "—" }
        return PanelMetadataFormatter.size(for: file, format: preferences.snapshot.sizeFormat, alwaysKB: showSizeInKB)
    }

    // MARK: - Date Text
    private func dateText(_ date: Date?) -> String {
        PanelMetadataFormatter.date(date, format: preferences.snapshot.dateFormat)
    }

    // MARK: - Cell Font

    private func cellFont(for column: ColumnID) -> Font {
        switch column {
        case .permissions:
            return .system(size: 11, design: .monospaced)
        case .size, .childCount, .dateModified, .dateCreated, .dateLastOpened, .dateAdded:
            return .system(size: 12).monospacedDigit()
        default:
            return .system(size: 12)
        }
    }

    // MARK: - Cell Color

    private func cellColor(for column: ColumnID) -> Color {
        if isParentEntry { return Color(nsColor: .systemGray).opacity(0.6) }
        if file.isHidden { return colorStore.activeTheme.hiddenFileColor }
        return column.columnColor(from: colorStore.activeTheme)
    }
}
