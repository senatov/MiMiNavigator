//
//  SelectionStatusBar.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 05.02.2026.
//  Description: Bottom status bar for each file panel.
//  Shows disk space / marked files info, filter bar, jump controls and position indicator.
//

import AppKit
import FileModelKit
import SwiftUI

// MARK: - Selection Status Bar
/// Bottom information bar displayed under each file panel.
struct SelectionStatusBar: View {

    // MARK: - Environment

    @Environment(AppState.self) private var appState

    // MARK: - Inputs

    let panelSide: FavPanelSide

    private var isLeftPanel: Bool {
        panelSide == .left
    }

    private var currentPath: String {
        currentURL.path
    }

    private var isFocused: Bool {
        appState.focusedPanel == panelSide
    }

    // MARK: - State

    @State private var colorStore = ColorThemeStore.shared
    @State private var viewModeStore = PanelViewModeStore.shared
    @State var gitStatusStore = GitPanelStatusStore.shared

    // MARK: - Derived Data

    /// Number of marked files
    private var markedCount: Int {
        markedFiles.count
    }

    /// Total size of marked files
    private var markedSize: Int64 {
        markedFiles.reduce(0) { $0 + $1.sizeInBytes }
    }

    private var markedStatusColor: Color {
        colorStore.activeTheme.markedFileColor
    }

    private var displayedPanelFiles: [CustomFile] {
        appState.displayedFiles(for: panelSide)
            .filter { !ParentDirectoryEntry.isParentEntry($0) && !$0.isDirectory }
    }

    private var visibleItemCount: Int {
        appState.displayedFiles(for: panelSide).count
    }

    private var unfilteredItemCount: Int {
        isLeftPanel ? appState.displayedLeftFiles.count : appState.displayedRightFiles.count
    }

    private var gitRefreshKey: Int {
        var hasher = Hasher()
        hasher.combine(currentPath)
        hasher.combine(isLeftPanel ? appState.leftFilesVersion : appState.rightFilesVersion)
        return hasher.finalize()
    }

    private var markedFiles: [CustomFile] {
        let marked = appState.markedFiles(for: panelSide)
        guard !marked.isEmpty else { return [] }
        return displayedPanelFiles.filter { marked.contains($0.id) }
    }

    /// Number of displayed files (excluding directories and ".." parent directory entry)
    private var totalFiles: Int {
        displayedPanelFiles.count
    }

    private var totalFilesSize: Int64 {
        displayedPanelFiles.reduce(0) { $0 + $1.sizeInBytes }
    }

    private var currentViewMode: PanelViewMode {
        appState.tabManager(for: panelSide).activeViewMode
    }

    /// Current URL for this panel
    var currentURL: URL {
        isLeftPanel ? appState.leftURL : appState.rightURL
    }

    /// Selected file index (1‑based). 0 if nothing selected.
    /// Cached by AppState → O(1)
    private var selectedIndex: Int {
        appState.selectedIndex(for: panelSide)
    }

    /// Formatted size of marked files
    private var formattedMarkedSize: String {
        formatKilobytes(markedSize)
    }

    private var markedStatusText: String {
        "\(formattedMarkedSize) / \(formatKilobytes(totalFilesSize)) in \(markedCount) / \(totalFiles) file(s)"
    }

    /// Active remote connection (if panel path is remote)
    private var remoteConnection: RemoteConnection? {
        guard AppState.isRemotePath(currentURL) else { return nil }
        return RemoteConnectionManager.shared.connection(for: currentURL)
    }

    /// Filter binding for the current panel
    private var filterQuery: Binding<String> {
        Binding(
            get: {
                isLeftPanel
                    ? appState.leftFilterQuery
                    : appState.rightFilterQuery
            },
            set: { newValue in
                if isLeftPanel {
                    appState.leftFilterQuery = newValue
                } else {
                    appState.rightFilterQuery = newValue
                }
            }
        )
    }

    // MARK: - Format Kilobytes
    private func formatKilobytes(_ value: Int64) -> String {
        let kilobytes = max(0, Int((value + 1_023) / 1_024))
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.groupingSeparator = ","
        let formatted = formatter.string(from: NSNumber(value: kilobytes)) ?? "\(kilobytes)"
        return "\(formatted) k"
    }

    // MARK: - Disk Space
    private var diskSpaceLabel: String {
        diskSpaceStatus?.label ?? "Free space unavailable"
    }

    private var diskSpaceStatus: VolumeStatusInfo.Capacity? {
        appState[panel: panelSide].diskSpaceStatus
    }

    // MARK: - Body

    var body: some View {
        HStack(spacing: 6) {
            leftInfoSection
            remoteBadgeSection
            gitSummarySection
            filterSection
            Spacer()
            thumbnailSliderSection
            positionIndicator
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .frame(height: 27)
        .background(
            LinearGradient(
                colors: [
                    Color(nsColor: .controlBackgroundColor).opacity(isFocused ? 0.94 : 0.74),
                    Color(nsColor: .windowBackgroundColor).opacity(isFocused ? 0.84 : 0.68)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color(nsColor: .separatorColor))
                .frame(height: 0.5)
        }
        .animation(.easeInOut(duration: 0.15), value: currentViewMode)
        .animation(.easeInOut(duration: 0.15), value: markedCount)
        .animation(.easeInOut(duration: 0.15), value: isFocused)
        .task(id: gitRefreshKey) {
            guard currentURL.isFileURL else { return }
            await gitStatusStore.refresh(directory: currentURL)
        }
        .task(id: currentPath) {
            while !Task.isCancelled {
                if NSApplication.shared.isActive {
                    await appState.refreshDiskSpace(for: panelSide)
                }
                // Local volumes are cheap to poll; remote panels pay a network
                // round-trip per poll, so they keep the slower cadence.
                let interval: Double = AppState.isRemotePath(currentURL) ? 15 : 5
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }

}

// MARK: - Sections
extension SelectionStatusBar {

    private var leftInfoSection: some View {

        Group {
            if markedCount > 0 {

                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(markedStatusColor)

                    Text(markedStatusText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(markedStatusColor)
                }

            } else {

                HStack(spacing: 4) {
                    Image(systemName: diskSpaceStatus?.systemImage ?? "internaldrive")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)

                    Text(diskSpaceLabel)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var remoteBadgeSection: some View {

        Group {
            if let conn = remoteConnection {

                HStack(spacing: 3) {

                    Image(
                        systemName:
                            conn.protocolType == .sftp
                            ? "lock.shield"
                            : "globe"
                    )
                    .font(.system(size: 9))

                    Text(conn.server.host)
                        .font(.system(size: 10, weight: .medium))
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule()
                        .fill(
                            conn.protocolType == .sftp
                                ? Color.green.opacity(0.15)
                                : Color.blue.opacity(0.15)
                        )
                )
                .foregroundStyle(
                    conn.protocolType == .sftp
                        ? .green
                        : .blue
                )
            }
        }
    }

    private var filterSection: some View {

        PanelFilterBar(
            query: filterQuery,
            panelSide: panelSide,
            resultCount: visibleItemCount,
            totalCount: unfilteredItemCount
        )
            .frame(minWidth: 170, maxWidth: 250)
    }

    private var thumbnailSliderSection: some View {

        Group {
            if currentViewMode == .thumbnail {
                ThumbnailSizeSlider(
                    value: Binding(
                        get: { viewModeStore.thumbSize(for: panelSide) },
                        set: { viewModeStore.setThumbSize($0, for: panelSide) }
                    ),
                    range: 16...900,
                    accentColor: colorStore.activeTheme.accentColor
                )
                .transition(.opacity.combined(with: .move(edge: .trailing)))
            }
        }
    }

    private var positionIndicator: some View {

        Group {

            if selectedIndex > 0 {

                Text("\(selectedIndex) / \(totalFiles)")
                    .monospacedDigit()
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

            } else {

                Text("\(visibleItemCount) items")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }

}

// MARK: - Jump Notifications
extension Notification.Name {

    static let jumpToFirst = Notification.Name("MiMi.jumpToFirst")
    static let jumpToLast = Notification.Name("MiMi.jumpToLast")
}
