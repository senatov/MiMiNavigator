// FilePanelView.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 11.08.2024.
//  Copyright © 2024 Senatov. All rights reserved.
//

import AppKit
import FileModelKit
import SwiftUI

// MARK: - File panel view for one side (left or right)
struct FilePanelView: View {
    @Environment(AppState.self) var appState
    @Environment(DragDropManager.self) var dragDropManager
    @AppStorage("panel.systemAccent") private var useSystemAccent = false
    @AppStorage("panel.fullFrame") private var fullFrame = false
    @State private var colorStore = ColorThemeStore.shared
    @State var viewModel: FilePanelViewModel
    @State var viewModeStore = PanelViewModeStore.shared
    let containerWidth: CGFloat
    @Binding var leftPanelWidth: CGFloat

    private var panelURL: URL {
        switch viewModel.panelSide {
            case .left:
                return appState.leftURL
            case .right:
                return appState.rightURL
        }
    }

    var currentMode: PanelViewMode {
        appState.tabManager(for: viewModel.panelSide).activeViewMode
    }

    var columnLayout: ColumnLayoutModel {
        ColumnLayoutStore.shared.layout(for: viewModel.panelSide)
    }

    private var rawFiles: [CustomFile] {
        appState.displayedFiles(for: viewModel.panelSide)
    }

    var files: [CustomFile] {
        rawFiles
    }

    var fileContentKey: String {
        makeFileContentKey(files: files, path: panelURL.path)
    }

    // MARK: - Init
    init(
        selectedSide: FavPanelSide,
        containerWidth: CGFloat,
        leftPanelWidth: Binding<CGFloat>,
        appState: AppState
    ) {
        self._leftPanelWidth = leftPanelWidth
        self.containerWidth = containerWidth
        self._viewModel = State(
            initialValue: FilePanelViewModel(
                panelSide: selectedSide,
                appState: appState
            )
        )
    }

    // MARK: - View
    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: 34)
            contentSection
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(Color(nsColor: .separatorColor).opacity(0.82))
                        .frame(height: 1)
                        .padding(.horizontal, 4)
                        .allowsHitTesting(false)
                }
            SelectionStatusBar(panelSide: viewModel.panelSide)
        }
        .padding(.horizontal, DesignTokens.grid / 2)
        .padding(.vertical, DesignTokens.grid - 2)
        .background(panelBackground)
        .frame(width: calculatedWidth)
        .animation(nil, value: leftPanelWidth)
        .transaction { tx in
            tx.disablesAnimations = true
            tx.animation = nil
        }
        .background(DesignTokens.panelBg)
        .overlay { panelEmptyStateOverlay }
        .overlay { navigationOverlay }
        .dragPreviewsFormation(.stack)
        .dropPreviewsFormation(.stack)
        .controlSize(.regular)
        .contentShape(Rectangle())
        .onChange(of: currentMode) { _, _ in
            registerNonListKeyboardCallbacks()
        }
        .panelFocus(panelSide: viewModel.panelSide) {
            appState.showFavTreePopup = false
        }
        .overlay(alignment: .top) {
            breadcrumbSection
                .padding(.horizontal, DesignTokens.grid / 2)
                .padding(.top, DesignTokens.grid - 2)
        }
    }

    // MARK: - View Sections
    private var breadcrumbSection: some View {
        StableKeyView(panelURL.path) {
            PanelBreadcrumbSection(
                panelSide: viewModel.panelSide,
                currentPath: panelURL,
                onPathChange: { newValue in
                    viewModel.handlePathChange(to: newValue)
                }
            )
        }
    }

    @ViewBuilder
    private var navigationOverlay: some View {
        if appState.navigatingPanel == viewModel.panelSide {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                    .tint(.accentColor)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Loading folder…")
                        .font(.system(size: 11, weight: .semibold))
                    Text(viewModel.panelSide == .left ? "Left panel" : "Right panel")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(0.24), lineWidth: 0.75)
            }
            .shadow(color: Color.black.opacity(0.16), radius: 5, y: 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, 46)
            .allowsHitTesting(false)
            .transition(.opacity)
            .animation(.easeInOut(duration: 0.15), value: appState.navigatingPanel)
        }
    }

    // MARK: - Binding to selected file ID
    var selectedIDBinding: Binding<CustomFile.ID?> {
        Binding<CustomFile.ID?>(
            get: {
                selectedFile?.id
            },
            set: { newValue in
                if newValue == nil {
                    clearSelectedFile()
                    appState.selectedDir.selectedFSEntity = nil
                    appState.showFavTreePopup = false
                }
            }
        )
    }

    private var selectedFile: CustomFile? {
        switch viewModel.panelSide {
            case .left:
                return appState.selectedLeftFile
            case .right:
                return appState.selectedRightFile
        }
    }

    private func setSelectedFile(_ file: CustomFile?) {
        switch viewModel.panelSide {
            case .left:
                appState.selectedLeftFile = file
            case .right:
                appState.selectedRightFile = file
        }
    }

    private func clearSelectedFile() {
        setSelectedFile(nil)
    }

    // MARK: - View mode picker bar — removed (list/grid moved to toolbar, slider to status bar)

    // MARK: - Panel background with focus indicator
    private var panelBackground: some View {
        let focused = appState.focusedPanel == viewModel.panelSide
        let theme = colorStore.activeTheme
        let active = useSystemAccent ? Color(nsColor: .controlAccentColor) : theme.panelBorderActive
        let shape = RoundedRectangle(cornerRadius: DesignTokens.radius, style: .continuous)
        return ZStack(alignment: .top) {
            shape.fill(focused ? DesignTokens.warmWhite : DesignTokens.card.opacity(0.92))
            shape.strokeBorder(focused && fullFrame ? active : theme.panelBorderInactive, lineWidth: theme.panelBorderWidth)
            if focused && !fullFrame {
                Capsule()
                    .fill(active)
                    .frame(height: max(1, theme.panelBorderWidth))
                    .padding(.horizontal, DesignTokens.radius)
            }
        }
        .shadow(color: Color.black.opacity(focused ? 0.08 : 0.035), radius: focused ? 3 : 1, x: 0, y: 1)
        .animation(.easeInOut(duration: 0.15), value: focused)
    }

    // MARK: - Calculated panel width
    private var calculatedWidth: CGFloat? {
        viewModel.panelSide == .left
            ? (leftPanelWidth > 0 ? leftPanelWidth : containerWidth / 2)
            : nil
    }

    // MARK: - Handle double click
    func handleDoubleClick(_ file: CustomFile) {
        appState.activateItem(file, on: viewModel.panelSide)
    }

    // MARK: - Open file with default app
    private func openFile(_ file: CustomFile) {
        let _ = log.debug(#function + ": \(file.nameStr)")
        let configuration = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.open(file.urlValue, configuration: configuration) { app, error in
            if let error = error {
                log.error("Failed to open file: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Generate content-aware key for file table refresh
    private func makeFileContentKey(files: [CustomFile], path: String?) -> String {
        var components: [String] = []
        components.append(path ?? "nil")
        components.append(String(files.count))

        // Include first few file names to detect content changes.
        for file in files.prefix(3) {
            components.append(file.nameStr)
        }
        // Include last file name
        if let last = files.last {
            components.append(last.nameStr)
        }

        return components.joined(separator: "|")
    }
}
