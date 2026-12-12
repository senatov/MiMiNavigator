// AppState+Lifecycle.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 15.03.2026.
// Copyright © 2025-2026 Senatov. All rights reserved.
// Description: App lifecycle — initialize, saveBeforeExit, spinner watchdog.
//   Guard against double-initialization from SwiftUI onAppear re-entry.

import AppKit
import FileModelKit
import Foundation

// MARK: - Lifecycle
extension AppState {

    private static var didInitialize = false

    func initialize() {
        guard !Self.didInitialize else {
            log.debug("[AppState] initialize() skipped — already done")
            return
        }
        Self.didInitialize = true
        log.info("[AppState] initialize() starting")

        StatePersistence.restoreTabs(into: self)
        syncPanelPathsToRestoredTabs()
        StatePersistence.restoreSorting(into: self)
        Task { @MainActor in
            await resolveStartupConnections()
            let showHidden = UserPreferences.shared.snapshot.showHiddenFiles
            let initialLeftPath = leftPath
            let initialRightPath = rightPath
            async let left = RecentDirectoryCache.shared.listing(at: initialLeftPath, showHidden: showHidden)
            async let right = RecentDirectoryCache.shared.listing(at: initialRightPath, showHidden: showHidden)
            let (cachedLeft, cachedRight) = await (left, right)
            if let cachedLeft, leftPath == initialLeftPath, directoryNavigationIDs[.left] == nil,
               !archiveState(for: .left).isInsideArchive {
                showCachedDirectory(cachedLeft, at: initialLeftPath, on: .left)
            }
            if let cachedRight, rightPath == initialRightPath, directoryNavigationIDs[.right] == nil,
               !archiveState(for: .right).isInsideArchive {
                showCachedDirectory(cachedRight, at: initialRightPath, on: .right)
            }
            leftTabManager.rememberActiveDirectoryMode()
            rightTabManager.rememberActiveDirectoryMode()
            await setScannerDirectory(leftPath, for: .left)
            await setScannerDirectory(rightPath, for: .right)
            await scanner.startMonitoring()
            await refreshFiles(for: .left)
            await refreshFiles(for: .right)
            selectionManager?.restoreSelectionsAndFocus()
            if self[panel: .left].selectedFile == nil {
                setSelectedFile(firstRealFile(in: displayedLeftFiles), for: .left)
            }
            startConfigurationAutosave()
            log.info("[AppState] initialize() async scan complete")
        }
    }

    // MARK: - Periodic Configuration Autosave
    func startConfigurationAutosave() {
        configurationAutosaveTask?.cancel()
        lastConfigurationAutosaveFingerprint = configurationAutosaveFingerprint()
        configurationAutosaveTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(300))
                guard let self, !Task.isCancelled, !isTerminating else { continue }
                let fingerprint = configurationAutosaveFingerprint()
                guard fingerprint != lastConfigurationAutosaveFingerprint else { continue }
                log.debug("[AppState] configuration changed; saving snapshot")
                saveConfigurationSnapshot()
                lastConfigurationAutosaveFingerprint = fingerprint
            }
        }
    }

    func saveBeforeExit() {
        configurationAutosaveTask?.cancel()
        configurationAutosaveTask = nil
        saveConfigurationSnapshot()
    }

    func saveConfigurationSnapshot() {
        UserPreferences.shared.capture(from: self)
        UserPreferences.shared.synchronize()
        MiMiDefaults.shared.synchronize()
        StatePersistence.saveBeforeExit(from: self)
    }

    private func configurationAutosaveFingerprint() -> String {
        let leftTabs = leftTabManager.tabs.map { "\($0.id.uuidString):\(Self.pathString(for: $0.url)):\($0.viewMode.rawValue)" }.joined(separator: "|")
        let rightTabs = rightTabManager.tabs.map { "\($0.id.uuidString):\(Self.pathString(for: $0.url)):\($0.viewMode.rawValue)" }
            .joined(separator: "|")
        return [
            leftPath,
            rightPath,
            selectedLeftFile?.pathStr ?? "",
            selectedRightFile?.pathStr ?? "",
            String(describing: sortKey),
            String(bSortAscending),
            String(showHiddenFiles),
            leftTabs,
            rightTabs,
        ]
        .joined(separator: "\u{1F}")
    }

    // MARK: - Resolve Restored Connections
    private func resolveStartupConnections() async {
        let remotePanels = FavPanelSide.allCases.filter { isRemotePanel($0) }
        let initial = Dictionary(uniqueKeysWithValues: remotePanels.map { ($0, url(for: $0)) })
        guard !remotePanels.isEmpty else { return }
        let manager = RemoteConnectionManager.shared
        for side in remotePanels { setLoading(side, true) }
        await manager.connectOnStartIfNeeded()
        for side in remotePanels {
            defer { setLoading(side, false) }
            let target = url(for: side)
            guard initial[side] == target, manager.connection(for: target) == nil else { continue }
            await recoverDisconnectedPanel(side, target: target)
        }
    }

    // MARK: - Restore Tab Paths
    private func syncPanelPathsToRestoredTabs() {
        leftURL = leftTabManager.activeTab.url
        rightURL = rightTabManager.activeTab.url
        leftNavigationHistory.navigateTo(leftURL)
        rightNavigationHistory.navigateTo(rightURL)
        log.info("[AppState] restored active tab paths L=\(leftPath) R=\(rightPath)")
    }
}
