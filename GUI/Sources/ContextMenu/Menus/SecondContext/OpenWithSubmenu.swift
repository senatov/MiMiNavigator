// OpenWithSubmenu.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 04.02.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Submenu for "Open With" action - shows available applications

import AppKit
import SwiftUI
import FileModelKit

/// Submenu showing applications that can open the selected file.
/// Applications are snapshotted during initialization to keep the submenu stable.
@MainActor
struct OpenWithSubmenu: View {
    let snapshot: Snapshot
    let menuID: String

    init(file: CustomFile, apps: [AppInfo]) {
        snapshot = Snapshot(file: file, apps: apps)
        menuID = snapshot.menuID

        log.debug("[OpenWithSubmenu] init id='\(menuID)' \(snapshot.debugSignature)")
    }

    // MARK: - Body
    var body: some View {
        Menu {
            menuContent
        } label: {
            menuLabel
        }
        .id(menuID)
        .onAppear {
            log.debug("[OpenWithSubmenu] appear id='\(menuID)' \(snapshot.debugSignature)")
        }
        .onDisappear {
            log.debug("[OpenWithSubmenu] disappear id='\(menuID)' \(snapshot.debugSignature)")
        }
    }

    // MARK: - Menu Content
    @ViewBuilder
    private var menuContent: some View {
        Button(contextTitle: "View as Text", systemImage: "doc.plaintext") {
            OpenWithService.shared.inspectContents(snapshot.fileURL, as: .text)
        }
        Button(contextTitle: "View as Hex", systemImage: "number.square") {
            OpenWithService.shared.inspectContents(snapshot.fileURL, as: .hex)
        }
        Divider()
        if snapshot.apps.isEmpty {
            emptyStateView
        } else {
            appButtonsSection
        }

        utilityButtonsSection
    }

    private var menuLabel: some View {
        ContextMenuLabel("Open With", systemImage: "arrow.up.right.square")
    }

    private var appButtonsSection: some View {
        Group {
            appButtons
            Divider()
        }
    }

    private var emptyStateView: some View {
        Text("No compatible applications found")
            .foregroundStyle(.secondary)
            .onAppear(perform: logEmptyState)
    }

    private var utilityButtonsSection: some View {
        Group {
            otherButton
            Divider()
            appStoreButton
        }
    }

    private func logEmptyState() {
        log.debug("[OpenWithSubmenu] empty state id='\(menuID)' file='\(snapshot.fileName)'")
    }

    @ViewBuilder
    private var appButtons: some View {
        ForEach(snapshot.apps) { app in
            appButton(for: app)
        }
    }

    private func appButton(for app: AppInfo) -> some View {
        Button {
            open(with: app)
        } label: {
            appRow(for: app)
        }
    }

    private var otherButton: some View {
        Button(action: openWithOther) { ContextMenuLabel("Other...", systemImage: "ellipsis") }
    }

    private var appStoreButton: some View {
        Button(action: openInAppStore) { ContextMenuLabel("App Store...", systemImage: "bag") }
    }

    @ViewBuilder
    private func appRow(for app: AppInfo) -> some View {
        Label {
            rowTitle(for: app)
        } icon: {
            Image(nsImage: app.icon)
        }
        .labelStyle(.titleAndIcon)
        .id(rowID(for: app))
        .onAppear {
            logAppRow(app)
        }
    }

    // MARK: - Constants
    private var defaultSuffix: String { "(Default)" }

    private func rowID(for app: AppInfo) -> String {
        "\(menuID)|\(app.bundleIdentifier)"
    }

    @ViewBuilder
    private func rowTitle(for app: AppInfo) -> some View {
        Text(app.isDefault ? "\(app.name) \(defaultSuffix)" : app.name)
    }

    // MARK: - Actions
    private func openWithOther() {
        log.debug("[OpenWithSubmenu] other id='\(menuID)' file='\(snapshot.fileName)'")
        OpenWithService.shared.showOpenWithPicker(for: snapshot.fileURL)
    }

    private func openInAppStore() {
        let query = makeAppStoreQuery()

        log.debug("[OpenWithSubmenu] appStore id='\(menuID)' file='\(snapshot.fileName)' ext='\(snapshot.fileExtension)'")
        log.debug("[OpenWithSubmenu] appStoreQuery id='\(menuID)' value='\(query)'")

        openAppStore(searchQuery: query)
    }

    private func open(with app: AppInfo) {
        log.debug("[OpenWithSubmenu] open id='\(menuID)' app='\(app.name)' file='\(snapshot.fileName)'")
        OpenWithService.shared.openFile(snapshot.fileURL, with: app)
    }

    private func logAppRow(_ app: AppInfo) {
        log.debug("[OpenWithSubmenu] row id='\(menuID)' bundle='\(app.bundleIdentifier)' default=\(app.isDefault) file='\(snapshot.fileName)'")
    }

    // MARK: - Private
    private func makeAppStoreQuery() -> String {
        snapshot.fileExtension.isEmpty ? "file opener" : "\(snapshot.fileExtension) file"
    }

    private func openAppStore(searchQuery: String) {
        guard let encodedQuery = searchQuery.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            log.error("[OpenWithSubmenu] failed to encode App Store query id='\(menuID)' file='\(snapshot.fileName)'")
            return
        }

        let urlString = "macappstore://search.itunes.apple.com/WebObjects/MZSearch.woa/wa/search?q=\(encodedQuery)"

        guard let appStoreURL = URL(string: urlString) else {
            log.error("[OpenWithSubmenu] failed to build App Store URL id='\(menuID)' file='\(snapshot.fileName)'")
            return
        }

        NSWorkspace.shared.open(appStoreURL)
    }
}
