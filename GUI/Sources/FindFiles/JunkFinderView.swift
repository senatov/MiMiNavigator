// JunkFinderView.swift
// MiMiNavigator
// Copyright © 2026 Senatov. All rights reserved.

import AppKit
import SwiftUI

// MARK: - Cleanup Tab
struct JunkFinderView: View {
    @State private var model = JunkFinderModel.shared
    @State private var sortOrder = [KeyPathComparator(\JunkCandidate.name)]
    @State private var highlightedIDs: Set<JunkCandidate.ID> = []
    @State private var showingDiagnostics = false
    @State private var showingExclusions = false
    @State private var columnCustomization: TableColumnCustomization<JunkCandidate>
    var appState: AppState?
    private static let columnsKey = "junkFinder.columns.v1"
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd.MM.yyyy HH:mm"
        return formatter
    }()

    private var sortedCandidates: [JunkCandidate] {
        model.candidates.sorted(using: sortOrder)
    }

    init(appState: AppState? = nil) {
        self.appState = appState
        let stored = MiMiDefaults.shared.data(forKey: Self.columnsKey)
        let decoded = stored.flatMap {
            try? JSONDecoder().decode(TableColumnCustomization<JunkCandidate>.self, from: $0)
        }
        var customization = decoded ?? TableColumnCustomization()
        customization[visibility: "number"] = .visible
        _columnCustomization = State(initialValue: customization)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 13) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Cleanup candidates").font(.headline)
                    Text(
                        "Automatic review of eligible local storage. Scans pause when the app is active or the Mac is busy, and resume from saved progress."
                    )
                    .font(.default)
                    .foregroundStyle(Color(#colorLiteral(red: 0, green: 0, blue: 0, alpha: 1)))
                    Text("For app leftovers older than 180 days, AI receives only entry names and categories. Diagnostics can also send aggregate statistics on request. File contents stay private.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("The browser sweep excludes the current system default. Other known browsers are offered for cache, cookies, history, and site storage inactive for more than 3 days. Clearing site data may sign you out.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("Closed-app caches are offered only after 90 days of inactivity and when they exceed 10 MB. System, identity, password-manager, and known browser caches are excluded from this pass.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("Known developer caches, including old Xcode indexes and package-manager caches, are listed only above 100 MB after 180 days of inactivity. Open files are checked again before anything moves to Trash.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                LocalAIControls()
            }
            .padding(14)
            HStack(spacing: 8) {
                if model.isScanning { ProgressView().controlSize(.small) }
                Text(model.status).font(.default).foregroundStyle(Color(#colorLiteral(red: 0.2549019754, green: 0.2745098174, blue: 0.3019607961, alpha: 1)))
                Spacer()
                Text("\(model.candidates.count) candidates").font(.caption.monospacedDigit())
                Button("Diagnostics…") { showingDiagnostics = true }
                Button("Excluded (\(model.excludedPaths.count))") { showingExclusions = true }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
            Divider()
            if model.candidates.isEmpty {
                ContentUnavailableView(
                    "No candidates yet", systemImage: "sparkle.magnifyingglass",
                    description: Text(
                        "Scanning starts automatically and waits for spare capacity. System, cloud, backup and development locations are excluded."
                    )
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                candidatesTable
            }
            Divider()
            HStack(spacing: 10) {
                Text("Review each item. Duplicate groups always retain one copy.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Clear Selection") { model.selectedIDs = [] }
                    .disabled(model.selectedIDs.isEmpty)
                Button("Move \(model.selectedIDs.count) to Trash", systemImage: "trash") { model.trashSelection() }
                    .disabled(model.selectedIDs.isEmpty || model.isTrashing)
            }
            .padding(12)
        }
        .onChange(of: columnCustomization) {
            guard let data = try? JSONEncoder().encode(columnCustomization) else { return }
            MiMiDefaults.shared.set(data, forKey: Self.columnsKey)
        }
        .sheet(isPresented: $showingDiagnostics) { CleanupDiagnosticsView(excluded: model.excludedPaths) }
        .sheet(isPresented: $showingExclusions) {
            exclusionsSheet
        }
    }

    // MARK: - Candidates Table
    private var candidatesTable: some View {
        let candidates = sortedCandidates
        let rowNumbers = Dictionary(uniqueKeysWithValues: candidates.enumerated().map { ($0.element.id, $0.offset + 1) })
        return Table(candidates, selection: $highlightedIDs, sortOrder: $sortOrder, columnCustomization: $columnCustomization) {
            TableColumn("#") { candidate in
                Text("\(rowNumbers[candidate.id] ?? 0)")
                    .font(.body.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .width(min: 30, ideal: 36, max: 50)
            .customizationID("number")
            .disabledCustomizationBehavior([.reorder, .visibility])
            TableColumn("Review") { candidate in
                Toggle(
                    "Review \(candidate.name)",
                    isOn: Binding(
                        get: { model.selectedIDs.contains(candidate.id) },
                        set: { selected in
                            if selected { model.selectedIDs.insert(candidate.id) } else { model.selectedIDs.remove(candidate.id) }
                        }
                    )
                )
                .labelsHidden()
            }
            .width(min: 55, ideal: 65, max: 80)
            .customizationID("review")
            TableColumn("Name", value: \.name) { candidate in
                HStack(spacing: 6) {
                    Image(nsImage: FileRowView.getSmartIcon(for: candidate.url))
                        .resizable().interpolation(.high)
                        .frame(width: DesignTokens.Row.iconSize, height: DesignTokens.Row.iconSize)
                    if candidate.kind == .emptyFolder || candidate.kind == .duplicateFolder {
                        Button {
                            navigate(to: candidate.url)
                        } label: {
                            Text(candidate.name).font(.body).foregroundStyle(Color.accentColor)
                                .underline().lineLimit(1).truncationMode(.middle)
                        }
                        .buttonStyle(.plain)
                        .disabled(appState == nil)
                        .accessibilityLabel("Open directory \(candidate.url.path) in the active panel")
                    } else {
                        Text(candidate.name).font(.body).lineLimit(1).truncationMode(.middle)
                    }
                }
                .help(candidate.url.path)
            }
            .width(min: 140, ideal: 220)
            .customizationID("name")
            TableColumn("Location", value: \.location) { candidate in
                Button {
                    navigate(to: candidate.url.deletingLastPathComponent())
                } label: {
                    Text(candidate.location)
                        .font(.body)
                        .foregroundStyle(Color.accentColor)
                        .underline()
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .disabled(appState == nil)
                .help("Open \(candidate.location) in the active panel")
                .accessibilityLabel("Open directory \(candidate.location) in the active panel")
            }
            .width(min: 160, ideal: 320)
            .customizationID("location")
            TableColumn("Date Mod.", value: \.sortableDate) { candidate in
                Text(candidate.modified.map { Self.dateFormatter.string(from: $0) } ?? "–")
                    .font(.body.monospacedDigit())
            }
            .width(min: 110, ideal: 150)
            .customizationID("date")
            TableColumn("Size", value: \.size) { candidate in
                Text(ByteCountFormatter.string(fromByteCount: candidate.size, countStyle: .file))
                    .font(.body.monospacedDigit())
            }
            .width(min: 65, ideal: 90)
            .customizationID("size")
            TableColumn("Kind", value: \.kind.rawValue) { candidate in
                Text(candidate.kind.rawValue).font(.body).lineLimit(1)
            }
            .width(min: 100, ideal: 130)
            .customizationID("kind")
            TableColumn("Review level") { candidate in
                Text(candidate.reviewLevel)
                    .font(.body)
                    .foregroundStyle(candidate.reviewLevel.hasPrefix("Sensitive") ? Color.red : Color.secondary)
                    .lineLimit(1)
                    .help(candidate.reviewLevel)
            }
            .width(min: 110, ideal: 170)
            .customizationID("reviewLevel")
            TableColumn("Reason") { candidate in
                Text(candidate.reason).font(.body).lineLimit(1).truncationMode(.tail)
                    .help(candidate.reason)
            }
            .width(min: 140, ideal: 300)
            .customizationID("reason")
        }
        .contextMenu(forSelectionType: JunkCandidate.ID.self) { selection in
            if let id = selection.first, let candidate = model.candidates.first(where: { $0.id == id }) {
                Button { navigate(to: candidate.url.deletingLastPathComponent()) } label: { ContextMenuLabel("Open Directory in Active Panel", systemImage: "folder") }
                    .disabled(appState == nil)
                Button { NSWorkspace.shared.activateFileViewerSelecting([candidate.url]) } label: { ContextMenuLabel("Reveal in Finder", systemImage: "arrow.up.right.square") }
                if let group = candidate.group {
                    Button { model.selectGroup(group) } label: { ContextMenuLabel("Select Copies Except One", systemImage: "checkmark.square") }
                }
                Button { model.exclude(candidate) } label: { ContextMenuLabel("Exclude This Item from Scans", systemImage: "minus.circle") }
            }
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .fileTableColumnDividerStyle()
    }

    // MARK: - Excluded Paths
    private var exclusionsSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Excluded from cleanup scans").font(.headline)
            Text("Excluded paths and everything inside excluded folders are skipped. Remove a path to include it again.")
                .font(.caption).foregroundStyle(.secondary)
            if model.excludedPaths.isEmpty {
                ContentUnavailableView("No exclusions", systemImage: "checkmark.circle")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(model.excludedPaths, id: \.self) { path in
                    HStack(spacing: 8) {
                        Text(path).lineLimit(1).truncationMode(.middle).help(path)
                        Spacer(minLength: 8)
                        Button("Remove") { model.removeExclusion(path) }
                    }
                }
            }
            HStack {
                Spacer()
                Button("Done") { showingExclusions = false }
            }
        }
        .padding(16)
        .frame(minWidth: 480, minHeight: 300)
    }

    // MARK: - Navigate to Candidate Directory
    private func navigate(to directoryURL: URL) {
        guard let appState else { return }
        let directory = directoryURL.standardizedFileURL.path
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory, isDirectory: &isDirectory), isDirectory.boolValue else { return }
        Task { await appState.navigateToDirectory(directory, on: appState.focusedPanel) }
    }
}
