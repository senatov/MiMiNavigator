// ParentFolderButton.swift
// MiMiNavigator

import FileModelKit
import SwiftUI

// MARK: - Parent Folder Button
struct ParentFolderButton: View {
    private var breadcrumbFont = BreadcrumbFontPreference()
    let panelSide: FavPanelSide
    @Environment(AppState.self) private var appState
    @Environment(DragDropManager.self) private var drag
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("breadcrumb.parentFontSize") private var labelSize = 0.0
    @State private var hovering = false
    @State private var targeted = false
    @State private var pulse = false

    private var destination: URL? {
        let url = appState.url(for: panelSide)
        let archive = appState.archiveState(for: panelSide)
        let atRoot = archive.isInsideArchive && archive.isAtArchiveRoot(currentPath: url.path)
        return DragDropTargetResolver.parentDestination(currentURL: url, archiveURLAtRoot: atRoot ? archive.archiveURL : nil)
    }

    // MARK: - Body
    var body: some View {
        let target = destination
        let theme = ColorThemeStore.shared.activeTheme
        let size = labelSize > 0 ? labelSize : theme.breadcrumbFontSize
        let highlighted = appState[panel: panelSide].parentHighlighted || targeted
            || (drag.dropTarget?.side == panelSide && drag.dropTarget?.isParent == true)
        Button {
            guard target != nil else { return }
            pulse.toggle()
            appState.focusedPanel = panelSide
            appState[panel: panelSide].parentHighlighted = false
            Task { await appState.navigateToParent(on: panelSide) }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrowshape.up")
                    .symbolEffect(.bounce, options: .nonRepeating, value: reduceMotion ? false : pulse)
                    .offset(y: hovering && !reduceMotion ? -1 : 0)
                Text("Parent")
                    .font(Font(breadcrumbFont.font(size: size, weight: .medium)))
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
        }
        .buttonStyle(BreadcrumbNavigationStyle(
            foreground: theme.parentEntryColor,
            highlighted: highlighted, highlightColor: theme.parentEntryColor
        ))
        .fixedSize(horizontal: true, vertical: false)
        .overlay { ParentStripCursorView(side: panelSide, isHovering: $hovering) }
        .animation(reduceMotion ? nil : .spring(duration: 0.22), value: hovering)
        .disabled(target == nil)
        .accessibilityLabel("Parent folder")
        .accessibilityValue(target.map { AppState.pathString(for: $0) } ?? "Root")
        .help(target.map { "Go up to " + AppState.pathString(for: $0) } ?? "Already at root")
        .modifier(DropTargetModifier(isValidTarget: target != nil, onDrop: { files in
            guard let target, !files.isEmpty else { return false }
            return drag.prepareTransfer(files: files, to: target, from: drag.dragSourcePanelSide)
        }, onTargetChange: { active in
            targeted = active
        }))
    }
}
