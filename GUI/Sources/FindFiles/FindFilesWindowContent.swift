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
    @State private var criteriaHeight: CGFloat = 320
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
                WindowMaterialBackground(tint: dialogBgColor) { dialogBgColor }.ignoresSafeArea()
                VStack(spacing: 0) {
                    // Keep the table mounted while AppKit finishes pending row updates.
                    ZStack {
                        VStack(spacing: 0) {
                            if selectedTab != .cleanup {
                                criteriaPane
                                    .frame(height: clampedCriteriaHeight(totalHeight: geometry.size.height))
                                FindFilesSplitDivider(
                                    criteriaHeight: $criteriaHeight,
                                    totalHeight: geometry.size.height,
                                    persistenceKey: criteriaHeightKey(for: selectedTab),
                                    minimumHeight: minimumCriteriaHeight
                                )
                            }
                            FindFilesResultsView(viewModel: viewModel, appState: appState)
                                .frame(maxHeight: .infinity)
                        }
                        .opacity(selectedTab == .cleanup ? 0 : 1)
                        .disabled(selectedTab == .cleanup)
                        .allowsHitTesting(selectedTab != .cleanup)
                        .accessibilityHidden(selectedTab == .cleanup)
                        if selectedTab == .cleanup {
                            VStack(spacing: 0) {
                                if viewModel.isRemoteLocation {
                                    FindFilesSearchLocation(viewModel: viewModel)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 8)
                                }
                                FindFilesModuleHeader(
                                    selection: $selectedTab,
                                    searchDirectory: viewModel.searchDirectory,
                                    isRemoteLocation: viewModel.isRemoteLocation
                                )
                                if viewModel.isRemoteLocation {
                                    RemoteCleanupView(searchDirectory: viewModel.searchDirectory)
                                        .id(viewModel.searchDirectory)
                                        .frame(maxHeight: .infinity)
                                } else {
                                    JunkFinderView(appState: appState)
                                        .frame(maxHeight: .infinity)
                                }
                            }
                        }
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
            log.info("[FindFiles] module \(oldTab.rawValue) -> \(newTab.rawValue), results=\(viewModel.results.count), state=\(viewModel.searchState)")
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
            FindFilesModuleHeader(
                selection: $selectedTab,
                searchDirectory: viewModel.searchDirectory,
                isRemoteLocation: viewModel.isRemoteLocation
            )
            inputAreaWithBorder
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
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(Color.accentColor.opacity(0.12))
                    )
            }

            Spacer()

            // Show in Panel — inject results into focused panel
            if let appState, !viewModel.results.isEmpty, !viewModel.isRemoteLocation {
                DownToolbarButtonView(title: "Show in Panel", systemImage: "sidebar.squares.left", iconTint: .blue) {
                    viewModel.cancelSearch()
                    viewModel.showInPanel(appState: appState)
                }
                .help("Display search results in the focused panel")
            }

            // Secondary actions collapse into a menu so the bar stays usable
            // on narrow windows instead of overlapping.
            Menu {
                Button {
                    FindFilesCoordinator.shared.showResultsWindow()
                } label: {
                    Label("Results Window", systemImage: "arrow.up.forward.square")
                }
                Button {
                    viewModel.clearResults()
                } label: {
                    Label("Clear Results", systemImage: "xmark.bin")
                }
                .disabled(viewModel.results.isEmpty || viewModel.searchState == .searching)
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.body)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("More actions")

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
    /// One-line, truncatable scan summary; keeps the status bar from
    /// overlapping on narrow windows.
    private var statsSummaryText: String {
        var parts = ["\(viewModel.stats.directoriesScanned) dirs", "\(viewModel.stats.filesScanned) files"]
        if viewModel.stats.archivesScanned > 0 { parts.append("\(viewModel.stats.archivesScanned) archives") }
        parts.append(viewModel.stats.formattedElapsed)
        parts.append(viewModel.stats.backend == .spotlight ? "Spotlight" : "find")
        if viewModel.stats.resultLimitReached { parts.append("result limit reached") }
        return parts.joined(separator: " · ")
    }

    /// HIG-compliant status bar: system colors, readable font, live path display during search
    private var statusBar: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 10) {
                HStack(spacing: 4) {
                    switch viewModel.searchState {
                    case .idle:
                        Image(systemName: "circle")
                            .foregroundStyle(.primary)
                        Text("Ready")
                            .foregroundStyle(.primary)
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
                            .foregroundStyle(.primary)
                        Text("Cancelled")
                            .foregroundStyle(.primary)
                    }
                }
                .font(.body)
                .fixedSize()

                FindFilesCriteriaHeader(criteria: viewModel.searchState == .idle
                    ? viewModel.activeCriteriaSummary : viewModel.submittedCriteriaSummary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 8)
            }
            if viewModel.stats.filesScanned > 0 {
                Text(statsSummaryText)
                    .font(DesignTokens.Typography.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if viewModel.searchState == .searching, !viewModel.stats.currentPath.isEmpty {
                Text(viewModel.stats.currentPath)
                    .font(.body.monospaced())
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.1), value: viewModel.stats.currentPath)
            }
        }
    }
}
