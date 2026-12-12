// ParentFolderButton.swift
// MiMiNavigator

import FileModelKit
import SwiftUI

// MARK: - Parent Folder Button
struct ParentFolderButton: View {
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
        Button {
            guard target != nil else { return }
            pulse.toggle()
            appState.focusedPanel = panelSide
            appState[panel: panelSide].parentHighlighted = false
            Task { await appState.navigateToParent(on: panelSide) }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 19, weight: .bold))
                    .symbolEffect(.bounce, options: .nonRepeating, value: reduceMotion ? false : pulse)
                    .offset(y: hovering && !reduceMotion ? -1.5 : 0)
                Text("Parent")
                    .font(.system(size: size, weight: .light))
                    .lineLimit(1)
            }
            .foregroundStyle(theme.parentEntryColor)
            .padding(.horizontal, 8)
            .frame(height: 27)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(theme.parentEntryColor.opacity(highlighted ? 0.28 : hovering ? 0.16 : 0.06)).interactive(), in: .capsule)
        .overlay { Capsule().strokeBorder(theme.parentEntryColor.opacity(highlighted ? 1 : 0.25), lineWidth: highlighted ? 2 : 0.75) }
        .overlay { ParentStripCursorView(side: panelSide, isHovering: $hovering) }
        .animation(reduceMotion ? nil : .spring(duration: 0.22), value: hovering)
        .disabled(target == nil)
        .opacity(target == nil ? 0.45 : 1)
        .accessibilityLabel("Parent folder")
        .accessibilityValue(target.map { AppState.pathString(for: $0) } ?? "Root")
        .help(target.map { "Go up to " + AppState.pathString(for: $0) } ?? "Already at root")
        .modifier(DropTargetModifier(isValidTarget: target != nil, isDropTargeted: $targeted, onDrop: { files in
            guard let target, !files.isEmpty else { return false }
            drag.prepareTransfer(files: files, to: target, from: drag.dragSourcePanelSide)
            return true
        }, onTargetChange: { active in
            targeted = active
            if active {
                drag.setDropTarget(target)
                drag.setDropDestinationOverride(target)
            } else if drag.dropDestinationOverride == target {
                drag.setDropDestinationOverride(nil)
            }
        }))
    }
}
