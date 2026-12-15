// ThumbnailGridView.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 06.03.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Grid view for thumbnail mode.
//   - QLThumbnailGenerator for images, video frames, PDF pages
//   - System file icon fallback when no content thumbnail is available
//   - File name + size shown below each cell
//   - Tappable cells with selection highlight
//   - Jump-to-edge buttons aligned with scrollbar

import AppKit
import FileModelKit
import QuickLookThumbnailing
import RenameKit
import SwiftUI

// MARK: - ThumbnailGridView

struct ThumbnailGridView: View {

    @Environment(AppState.self) var appState
    @State private var hasScrollableContent = false
    @State private var scrollReference = PanelScrollReference()

    let files: [CustomFile]
    let selectedID: CustomFile.ID?
    let panelSide: FavPanelSide
    let cellSize: CGFloat
    let onSelect: (CustomFile) -> Void
    let onDoubleClick: (CustomFile) -> Void

    private let columnSpacing: CGFloat = 8

    private let horizontalPadding: CGFloat = 20

    private var markedIDs: Set<String> {
        appState.markedFiles(for: panelSide)
    }

    private func handleSelection(for file: CustomFile, modifiers: ClickModifiers) {
        guard !ParentDirectoryEntry.isParentEntry(file) else { return }
        onSelect(file)
        appState.handleClickWithModifiers(on: file, modifiers: modifiers)
    }

    // MARK: - Body
    var body: some View {
        GeometryReader { geometry in
            let metrics = ThumbnailGridMetrics(
                panelWidth: geometry.size.width,
                preferredSize: cellSize,
                horizontalPadding: horizontalPadding,
                columnSpacing: columnSpacing
            )
            ScrollViewReader { scrollProxy in
                PanelScrollView(hasScrollableContent: hasScrollableContent, onCapture: { [ref = $scrollReference] in ref.wrappedValue = PanelScrollReference(view: $0) }) {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(metrics.columnWidth), spacing: columnSpacing, alignment: .top), count: metrics.columnCount), alignment: .leading, spacing: 10) {
                        ForEach(files, id: \.id) { file in
                            ThumbnailCellView(
                                file: file,
                                cellSize: metrics.thumbnailSize,
                                cellWidth: metrics.columnWidth,
                                isSelected: selectedID == file.id || markedIDs.contains(file.id),
                                panelSide: panelSide,
                                onDoubleClick: onDoubleClick
                            )
                            .id(file.id)
                            .anchorPreference(key: ThumbnailCellFramesKey.self, value: .bounds) { [file.id: $0] }
                        }
                    }
                    .frame(width: metrics.contentWidth, alignment: .leading)
                    .padding(.horizontal, horizontalPadding / 2)
                    .padding(.vertical, 10)
                }
                .onScrollGeometryChange(for: Bool.self) { $0.contentSize.height > $0.containerSize.height + 1 } action: { _, scrollable in
                    hasScrollableContent = scrollable
                }
                .onChange(of: selectedID) { _, selectedID in
                    if let selectedID { scrollProxy.scrollTo(selectedID) }
                }
                .onChange(of: appState.inlineRename.activeFileID) { _, fileID in
                    guard let fileID, appState.inlineRename.panelTag == (panelSide == .left ? 0 : 1),
                          let file = files.first(where: { AnyHashable($0.id) == fileID }) else { return }
                    scrollProxy.scrollTo(file.id)
                }
            }
            .overlayPreferenceValue(ThumbnailCellFramesKey.self) { anchors in
                GeometryReader { proxy in
                    DragOverlayView(
                        panelSide: panelSide,
                        scrollView: nil,
                        rows: { [files] in files },
                        gridFrames: anchors.mapValues { proxy[$0] },
                        onMouseDownFile: { file, modifiers in
                            handleSelection(for: file, modifiers: modifiers)
                        }
                    )
                }
            }
        }
        .overlay(alignment: .trailing) {
            ScrollBarJumpButtons(panelSide: panelSide, rowCount: files.count)
                .offset(x: ScrollBarConfig.thumbnailAlignmentInset)
        }
        .onReceive(NotificationCenter.default.publisher(for: .jumpToFirst)) { notification in
            if notification.object as? FavPanelSide == panelSide { scrollToEdge(top: true) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .jumpToLast)) { notification in
            if notification.object as? FavPanelSide == panelSide { scrollToEdge(top: false) }
        }
    }

    // MARK: - Jump to Edge
    private func scrollToEdge(top: Bool) {
        guard let scrollView = scrollReference.view else { return }
        let clipView = scrollView.contentView
        let documentHeight = scrollView.documentView?.bounds.height ?? 0
        let targetY = top ? 0 : max(0, documentHeight - clipView.bounds.height)
        clipView.scroll(to: NSPoint(x: clipView.bounds.minX, y: targetY))
        scrollView.reflectScrolledClipView(clipView)
    }

}

// MARK: - Thumbnail Cell Frames
private struct ThumbnailCellFramesKey: PreferenceKey {
    static let defaultValue: [CustomFile.ID: Anchor<CGRect>] = [:]
    static func reduce(value: inout [CustomFile.ID: Anchor<CGRect>], nextValue: () -> [CustomFile.ID: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

// MARK: - ThumbnailCellView

private struct ThumbnailCellView: View {
    @State private var preferences = UserPreferences.shared

    let file: CustomFile
    let cellSize: CGFloat
    let cellWidth: CGFloat
    let isSelected: Bool
    let panelSide: FavPanelSide
    let onDoubleClick: (CustomFile) -> Void

    @Environment(\.displayScale) private var displayScale
    @State private var thumbnail: NSImage? = nil
    @State private var thumbnailRevision: ThumbnailRevision?
    @State private var completedThumbnailRevision: ThumbnailRevision?
    @State private var metadata: (revision: ThumbnailRevision, value: ThumbnailMetadata)?
    @State private var isHovered = false

    @Environment(AppState.self) private var appState

    private var imageSize: CGSize {
        let edge = max(1, cellSize - 8)
        guard let size = currentThumbnail?.size, size.width > 0, size.height > 0 else {
            return CGSize(width: edge, height: edge)
        }
        let scale = edge / max(size.width, size.height)
        return CGSize(width: size.width * scale, height: size.height * scale)
    }

    private var revision: ThumbnailRevision {
        ThumbnailRevision(url: file.urlValue, modifiedDate: file.modifiedDate, byteCount: file.sizeInBytes)
    }

    private var currentThumbnail: NSImage? {
        thumbnailRevision == revision ? thumbnail : nil
    }

    // MARK: - Body
    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.accentColor.opacity(0.18)
                            : (isHovered ? Color.primary.opacity(0.06) : Color.clear)
                    )
                    .frame(width: imageSize.width + 8, height: imageSize.height + 8)

                if let img = currentThumbnail {
                    Image(nsImage: img)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: imageSize.width, height: imageSize.height)
                        .background {
                            Color.clear
                                .glassEffect(.regular, in: .rect(cornerRadius: 6))
                                .padding(-3)
                        }
                        .background {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color.black.opacity(0.15))
                                .shadow(color: .black.opacity(0.22), radius: 5, x: 0, y: 3)
                                .padding(-2)
                        }
                } else {
                    fallbackIcon
                        .frame(width: imageSize.width, height: imageSize.height)
                }

                if isSelected {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.accentColor, lineWidth: 2)
                        .frame(width: imageSize.width + 8, height: imageSize.height + 8)
                }
            }
            .frame(width: cellSize, height: cellSize)

            // Selected files reveal the complete name without changing the image size.
            nameView

            if !file.isDirectory {
                fileMetadata
            }
        }
        .frame(width: cellWidth)
        .contentShape(Rectangle())
        .onHover { [hover = $isHovered] in hover.wrappedValue = $0 }
        .onTapGesture(count: 2) { [weak file, onDoubleClick] in
            if let file { onDoubleClick(file) }
        }
        .contextMenu { [weak file, panelSide] in
            if let file { FileItemContextMenu(file: file, panelSide: panelSide, showsPhotoMetadataAction: true) }
        }
        .task(id: ThumbnailLoadID(revision: revision, width: Int(cellSize.rounded()), scale: displayScale)) {
            await loadThumbnail(for: revision)
        }
        .task(id: completedThumbnailRevision == revision ? revision : nil) {
            let requestedRevision = revision
            guard completedThumbnailRevision == requestedRevision,
                  metadata?.revision != requestedRevision else { return }
            do {
                try await Task.sleep(for: .milliseconds(150))
            } catch {
                return
            }
            guard let value = await ThumbnailMetadata.load(from: requestedRevision.url, knownCreationDate: file.creationDate),
                  !Task.isCancelled else { return }
            metadata = (requestedRevision, value)
        }
    }

    // MARK: - Name View
    @ViewBuilder
    private var nameView: some View {
        if InlineRenameCommitter.isActive(file: file, panel: panelSide, appState: appState) {
            InlineRenameField(
                text: Bindable(appState.inlineRename).editedName,
                originalName: appState.inlineRename.originalName,
                nameWidth: max(0, cellWidth - 4),
                preservesExtension: !file.isDirectory,
                onCommit: { commitInlineRename() },
                onCancel: { appState.inlineRename.cancel() }
            )
            .font(.system(size: 11))
            .frame(width: max(0, cellWidth - 4))
        } else {
            Text(isSelected ? file.nameStr : compactName)
                .font(.system(size: 11))
                .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
                .lineLimit(isSelected ? nil : 1)
                .truncationMode(.middle)
                .multilineTextAlignment(.center)
                .frame(width: max(0, cellWidth - 4))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(file.nameStr)
        }
    }

    // MARK: - Compact filename
    private var compactName: String {
        let name = file.nameStr
        guard name.count > 36 else { return name }
        return String(name.prefix(22)) + "…" + String(name.suffix(13))
    }

    // MARK: - File metadata
    private var fileMetadata: some View {
        let format = preferences.snapshot.dateFormat
        let size = PanelMetadataFormatter.size(file.sizeInBytes, format: preferences.snapshot.sizeFormat, alwaysKB: preferences.snapshot.showSizeInKB)
        let modified = PanelMetadataFormatter.date(file.modifiedDate, format: format)
        let details = metadata?.revision == revision ? metadata?.value : nil
        let mapProvider = preferences.snapshot.photoMapProvider
        let mapLabel = "Open photo location in \(mapProvider.title)"
        let creationLabel = details?.photoDate != nil ? "Photo date" : "File created"
        let created = PanelMetadataFormatter.date(details?.photoDate ?? details?.creationDate, format: format)
        return VStack(spacing: 0) {
            HStack(spacing: 4) {
                Label(size, systemImage: "internaldrive")
                if !modified.isEmpty {
                    Label(modified, systemImage: "clock")
                        .accessibilityLabel("Modified: \(modified)")
                        .help("Modified: \(modified)")
                }
            }
            HStack(spacing: 4) {
                if !created.isEmpty {
                    Label(created, systemImage: "calendar")
                        .accessibilityLabel("\(creationLabel): \(created)")
                        .help("\(creationLabel): \(created)")
                }
                if let location = details?.location, let mapURL = mapProvider.url(for: location) {
                    Link(destination: mapURL) {
                        Image(systemName: "globe")
                            .frame(width: 16, height: 16)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                    .accessibilityLabel(mapLabel)
                    .help(mapLabel)
                }
            }
            .frame(width: cellWidth, height: 16)
        }
        .font(.system(size: 10))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    // MARK: - Commit Inline Rename
    private func commitInlineRename() {
        InlineRenameCommitter.commit(file: file, panel: panelSide, appState: appState)
    }

    // MARK: - Fallback system file icon
    private var fallbackIcon: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: file.urlValue.path))
            .resizable()
            .scaledToFit()
            .padding(12)
    }

    // MARK: - Thumbnail loading via QLThumbnailGenerator
    @MainActor
    private func loadThumbnail(for requestedRevision: ThumbnailRevision) async {
        guard !Task.isCancelled else { return }
        let url = requestedRevision.url
        guard !file.isDirectory, url.isFileURL else { return }
        defer {
            if !Task.isCancelled { completedThumbnailRevision = requestedRevision }
        }
        let edge = max(1, cellSize - 8)
        let size = CGSize(width: edge, height: edge)
        let scale = displayScale
        if let image = await ThumbnailImageLoader.image(for: url, pixelEdge: Int(edge * scale)) {
            guard !Task.isCancelled else { return }
            thumbnailRevision = requestedRevision
            thumbnail = image
            return
        }
        guard !Task.isCancelled else { return }
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: size,
            scale: scale,
            representationTypes: .thumbnail
        )
        do {
            let rep = try await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)
            guard !Task.isCancelled else { return }
            thumbnailRevision = requestedRevision
            thumbnail = rep.nsImage
        } catch {
            guard !Task.isCancelled, VideoFramePreview.supports(url) else { return }
            let frame = await VideoFramePreview.image(for: url, edge: Int(edge * scale))
            guard !Task.isCancelled else { return }
            guard let frame else { return }
            thumbnailRevision = requestedRevision
            thumbnail = frame
        }
    }
}

// MARK: - ThumbnailLoadID

private struct ThumbnailLoadID: Hashable {
    let revision: ThumbnailRevision
    let width: Int
    let scale: CGFloat
}

// MARK: - Thumbnail file revision

private struct ThumbnailRevision: Hashable {
    let url: URL
    let modifiedDate: Date?
    let byteCount: Int64
}
