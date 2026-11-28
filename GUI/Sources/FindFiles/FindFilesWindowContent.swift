// FindFilesWindowContent.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 11.02.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Main content view for the standalone Find Files window

import SwiftUI

// MARK: - Find Files Window Content
struct FindFilesWindowContent: View {
    @Bindable var viewModel: FindFilesViewModel
    var appState: AppState?
    @State private var selectedTab: FindFilesTab = .general
    @State private var criteriaHeight: CGFloat = 10000
    @State private var didRestoreLayout = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var dialogBgColor: Color {
        let store = ColorThemeStore.shared
        if !store.hexDialogBackground.isEmpty, let c = Color(hex: store.hexDialogBackground) {
            return c
        }
        return store.activeTheme.dialogBackground
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                dialogBgColor.ignoresSafeArea()
                VStack(spacing: 0) {
                    if selectedTab == .cleanup {
                        if viewModel.isRemoteLocation {
                            FindFilesSearchLocation(viewModel: viewModel)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                        }
                        moduleHeader
                        if viewModel.isRemoteLocation {
                            RemoteCleanupView(searchDirectory: viewModel.searchDirectory)
                                .id(viewModel.searchDirectory)
                                .frame(maxHeight: .infinity)
                        } else {
                            JunkFinderView(appState: appState)
                                .frame(maxHeight: .infinity)
                        }
                    } else {
                        criteriaPane
                            .frame(height: clampedCriteriaHeight(totalHeight: geometry.size.height))
                        FindFilesSplitDivider(
                            criteriaHeight: $criteriaHeight,
                            totalHeight: geometry.size.height,
                            persistenceKey: criteriaHeightKey(for: selectedTab),
                            minimumHeight: minimumCriteriaHeight
                        )
                        FindFilesResultsView(viewModel: viewModel, appState: appState)
                            .frame(maxHeight: .infinity)
                    }
                    Rectangle()
                        .fill(Color(nsColor: .separatorColor))
                        .frame(height: 1)
                    if selectedTab != .cleanup {
                        statusBar
                            .padding(.horizontal, 16)
                            .padding(.vertical, 5)
                    }
                }
                .font(DesignTokens.Typography.body)
                .keyboardFocusSection()
            }
        }
        .onAppear {
            guard !didRestoreLayout else { return }
            didRestoreLayout = true
            if let rawTab = MiMiDefaults.shared.string(forKey: "findFiles.selectedTab"),
               let restoredTab = FindFilesTab(rawValue: rawTab)
            {
                selectedTab = restoredTab
            }
            criteriaHeight = restoredCriteriaHeight(for: selectedTab)
            viewModel.activeModule = selectedTab
        }
        .onChange(of: selectedTab) { oldTab, newTab in
            guard viewModel.activeModule != newTab else { return }
            if oldTab != .cleanup { MiMiDefaults.shared.set(Double(criteriaHeight), forKey: criteriaHeightKey(for: oldTab)) }
            if newTab != .cleanup { criteriaHeight = restoredCriteriaHeight(for: newTab) }
            viewModel.activeModule = newTab
            MiMiDefaults.shared.set(newTab.rawValue, forKey: "findFiles.selectedTab")
        }
        .onChange(of: viewModel.usesTemplateEditor) { oldValue, _ in
            MiMiDefaults.shared.set(Double(criteriaHeight), forKey: criteriaHeightKey(for: .advanced, templates: oldValue))
            criteriaHeight = restoredCriteriaHeight(for: .advanced)
        }
        .sheet(isPresented: Binding(
            get: { viewModel.showPasswordDialog },
            set: { viewModel.showPasswordDialog = $0 }
        )) {
            ArchivePasswordDialog(
                archiveName: viewModel.passwordArchiveName,
                password: Binding(
                    get: { viewModel.archivePassword },
                    set: { viewModel.archivePassword = $0 }
                ),
                onSubmit: { viewModel.submitArchivePassword() },
                onSkip: { viewModel.skipArchive() }
            )
        }
        .inAppNoticeHost(scope: .findFiles)
        .onChange(of: viewModel.errorMessage) { _, message in
            guard let message else { return }
            InAppNoticeCenter.shared.showBanner(title: "Search Error", message: message, scope: .findFiles)
            viewModel.errorMessage = nil
        }
        .onDisappear {
            if selectedTab != .cleanup { MiMiDefaults.shared.set(Double(criteriaHeight), forKey: criteriaHeightKey(for: selectedTab)) }
            viewModel.savePreferences()
        }
    }

    // MARK: - Criteria Pane

    private var criteriaPane: some View {
        VStack(spacing: 0) {
            FindFilesSearchLocation(viewModel: viewModel)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            moduleHeader
            ZStack {
                inputAreaWithBorder
                if viewModel.searchState == .searching {
                    searchSpinnerOverlay
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            FindFilesActiveFiltersBar(viewModel: viewModel)
                .padding(.horizontal, 12)
                .padding(.top, 6)
            actionBar
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(actionBarBackground)
                .overlay(alignment: .top) {
                    Rectangle().fill(DialogColors.border.opacity(0.45)).frame(height: 0.5)
                }
                .padding(.top, 8)
        }
    }

    // MARK: - Module Header
    private var moduleHeader: some View {
        HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .shadow(color: Color.accentColor.opacity(0.22), radius: 3, y: 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(selectedTab == .cleanup ? "Cleanup" : "File Search")
                        .font(.headline)
                    Text(selectedTab == .cleanup && !viewModel.isRemoteLocation
                        ? "Automatic review of accessible local files"
                        : viewModel.searchDirectory.isEmpty ? "Choose a location" : viewModel.searchDirectory)
                        .font(DesignTokens.Typography.path)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 16)
                HStack(spacing: 4) {
                    FindFilesTabButton(title: "Search", icon: "magnifyingglass", isSelected: selectedTab == .general) { selectedTab = .general }
                    FindFilesTabButton(title: "Advanced", icon: "slider.horizontal.3", isSelected: selectedTab == .advanced) { selectedTab = .advanced }
                    FindFilesTabButton(title: "Cleanup", icon: "sparkles", isSelected: selectedTab == .cleanup) { selectedTab = .cleanup }
                }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) {
            Rectangle().fill(DialogColors.border.opacity(0.55)).frame(height: 0.5)
        }
    }

    // MARK: - Input Area with Border

    private var inputAreaWithBorder: some View {
        Group {
            switch selectedTab {
            case .general:
                FindFilesGeneralTab(viewModel: viewModel)
            case .advanced:
                FindFilesAdvancedTab(viewModel: viewModel)
            case .cleanup:
                EmptyView()
            }
        }
        .frame(maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(DialogColors.base.opacity(0.72))
                .shadow(color: .black.opacity(0.045), radius: 4, y: 1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(DialogColors.border.opacity(0.72), lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - Action Bar

    private var actionBar: some View {
        HStack(spacing: 10) {
            // Result count badge (left side)
            if !viewModel.results.isEmpty {
                Text(viewModel.stats.resultLimitReached
                    ? "\(viewModel.results.count)+ found · refine search"
                    : "\(viewModel.results.count) found")
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(Color.accentColor.opacity(0.12))
                    )
            }

            Spacer()
            DownToolbarButtonView(title: "Results Window", systemImage: "arrow.up.forward.square", iconTint: .blue) {
                FindFilesCoordinator.shared.showResultsWindow()
            }
            .help("Open live search results in a separate resizable window")

            // Show in Panel — inject results into focused panel
            if let appState, !viewModel.results.isEmpty, !viewModel.isRemoteLocation {
                DownToolbarButtonView(title: "Show in Panel", systemImage: "sidebar.squares.left", iconTint: .blue) {
                    viewModel.cancelSearch()
                    viewModel.showInPanel(appState: appState)
                }
                .help("Display search results in the focused panel")
            }

            DownToolbarButtonView(title: "Clear Results", systemImage: "xmark.bin", iconTint: .blue) {
                viewModel.clearResults()
            }
            .disabled(viewModel.results.isEmpty || viewModel.searchState == .searching)

            // Primary: Search / Stop (rightmost)
            if viewModel.searchState == .searching {
                DownToolbarButtonView(title: "Stop", systemImage: "stop.fill", iconTint: .red) {
                    viewModel.cancelSearch()
                }
                .keyboardShortcut(.escape, modifiers: [])
            } else {
                DownToolbarButtonView(title: "Search", systemImage: "magnifyingglass", iconTint: .blue) {
                    viewModel.startSearch()
                }
                .keyboardShortcut(.return, modifiers: [])
            }
        }
    }

    private var actionBarBackground: some View {
        DialogColors.stripe.opacity(0.35)
    }

    private func clampedCriteriaHeight(totalHeight: CGFloat) -> CGFloat {
        min(max(criteriaHeight, minimumCriteriaHeight), max(minimumCriteriaHeight, totalHeight - 160))
    }

    private func criteriaHeightKey(for tab: FindFilesTab, templates: Bool? = nil) -> String {
        guard tab == .advanced else { return "findFiles.criteriaPaneHeight.compact.general" }
        return (templates ?? viewModel.usesTemplateEditor)
            ? "findFiles.criteriaPaneHeight.balanced.templates"
            : "findFiles.criteriaPaneHeight.balanced.manual"
    }

    private func restoredCriteriaHeight(for tab: FindFilesTab) -> CGFloat {
        let storedHeight = MiMiDefaults.shared.double(forKey: criteriaHeightKey(for: tab))
        guard storedHeight > 0 else { return tab == .general ? 320 : viewModel.usesTemplateEditor ? 500 : 700 }
        return CGFloat(storedHeight)
    }

    private var minimumCriteriaHeight: CGFloat {
        selectedTab == .general ? 260 : 360
    }

    // MARK: - Status Bar
    /// HIG-compliant status bar: system colors, readable font, live path display during search
    private var statusBar: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 10) {
                HStack(spacing: 4) {
                    switch viewModel.searchState {
                    case .idle:
                        Image(systemName: "circle")
                            .foregroundStyle(.secondary)
                        Text("Ready")
                            .foregroundStyle(.secondary)
                    case .searching:
                        ProgressView()
                            .controlSize(.small)
                        Text("Searching\u{2026}")
                            .foregroundStyle(.primary)
                    case .paused:
                        Image(systemName: "pause.circle.fill")
                            .foregroundStyle(.yellow)
                        Text("Paused")
                            .foregroundStyle(.primary)
                    case .completed:
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text("Completed")
                            .foregroundStyle(.primary)
                    case .cancelled:
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                        Text("Cancelled")
                            .foregroundStyle(.secondary)
                    }
                }
                .font(DesignTokens.Typography.caption)

                FindFilesCriteriaHeader(criteria: viewModel.searchState == .idle
                    ? viewModel.activeCriteriaSummary : viewModel.submittedCriteriaSummary)
                Spacer()
                if viewModel.stats.filesScanned > 0 {
                    HStack(spacing: 6) {
                        Text("\(viewModel.stats.directoriesScanned) dirs")
                        Text("\u{00B7}")
                        Text("\(viewModel.stats.filesScanned) files")
                        if viewModel.stats.archivesScanned > 0 {
                            Text("\u{00B7}")
                            Text("\(viewModel.stats.archivesScanned) archives")
                        }
                        Text("\u{00B7}")
                        Text(viewModel.stats.formattedElapsed)
                        Text("\u{00B7}")
                        Text(viewModel.stats.backend == .spotlight ? "Spotlight" : "find")
                        if viewModel.stats.resultLimitReached {
                            Text("\u{00B7} result limit reached")
                                .foregroundStyle(.orange)
                        }
                    }
                    .font(DesignTokens.Typography.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                }
            }
            if viewModel.searchState == .searching, !viewModel.stats.currentPath.isEmpty {
                Text(viewModel.stats.currentPath)
                    .font(DesignTokens.Typography.path)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.1), value: viewModel.stats.currentPath)
            }
        }
    }

    // MARK: - Search Spinner Overlay
    /// Large non-blocking spinner centered over the input area during search.
    /// Uses allowsHitTesting(false) so all inputs remain fully interactive.
    private var searchSpinnerOverlay: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.ultraThinMaterial.opacity(0.5))
            VStack(spacing: 8) {
                ProgressView()
                    .controlSize(.large)
                    .scaleEffect(3)
                    .frame(width: 96, height: 96)
                Text("\(viewModel.results.count) found")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .allowsHitTesting(false)
        .transition(reduceMotion ? .identity : .opacity.animation(.easeInOut(duration: 0.2)))
    }
}
