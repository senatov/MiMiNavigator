// DualDirectoryScanner.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 11.12.24.
// Copyright © 2024 Senatov. All rights reserved.
// Description: Core actor state and lifecycle for dual-panel directory scanning.

import FileModelKit
import Foundation
import SwiftUI

actor DualDirectoryScanner {
    let appState: AppState
    var fileCache = FileCache.shared

    // MARK: - Timers

    var leftTimer: DispatchSourceTimer?
    var rightTimer: DispatchSourceTimer?

    // MARK: - FSEvents watchers

    var leftFSEvents: FSEventsDirectoryWatcher?
    var rightFSEvents: FSEventsDirectoryWatcher?

    var leftWatchedPath: String?
    var rightWatchedPath: String?
    var requestedWatchedPath: [FavPanelSide: String] = [:]
    var watcherRequestID: [FavPanelSide: UUID] = [:]
    var activeWatcherID: [FavPanelSide: UUID] = [:]

    // MARK: - Debounce / scan state

    var lastFSEventsPatch: [FavPanelSide: Date] = [:]
    var pendingPatches: [FavPanelSide: (watcher: UUID, patch: FSEventsDirectoryWatcher.DirectoryPatch)] = [:]
    var batchMutationDepth = 0
    var batchFlushTask: Task<Void, Never>?
    let fallbackScanInterval: TimeInterval = 5 * 60
    let watcherIntegrityScanInterval: TimeInterval = 30 * 60

    var scanInProgress: [FavPanelSide: Bool] = [.left: false, .right: false]
    var activeScanTask: [FavPanelSide: Task<Void, Never>] = [:]
    var scanGeneration: [FavPanelSide: Int] = [.left: 0, .right: 0]
    var lastFullScan: [FavPanelSide: Date] = [:]
    /// Tracks last scan duration per side for adaptive cooldown.
    /// Large dirs get longer cooldown to avoid re-scanning every 3s.
    var lastScanDuration: [FavPanelSide: TimeInterval] = [:]

    let scanCooldown: TimeInterval = 3
    let mountedVolumeScanTimeout: TimeInterval = 8
    /// Generic scan timeout for ANY directory (local or remote).
    /// Prevents multi-minute hangs on huge flat dirs (e.g. Outlook 19k logs).
    let genericScanTimeout: TimeInterval = 20
    // MARK: - MainActor publish state

    @MainActor var lastUpdateTime: [FavPanelSide: Date] = [:]
    @MainActor var lastContentHashOnMain: [FavPanelSide: Int] = [:]
    @MainActor var lastPublishedPathOnMain: [FavPanelSide: String] = [:]
    @MainActor var publishGenerationOnMain: [FavPanelSide: Int] = [:]

    // MARK: - Derived values

    var refreshInterval: Int {
        Int(AppConstants.Scanning.refreshInterval)
    }

    init(appState: AppState) {
        self.appState = appState
    }

    // MARK: - Batch Mutation
    func beginBatchMutation() async {
        batchMutationDepth += 1
        // A scan already in flight would keep competing with the file
        // operation for I/O; cancel it so the copy gets the disk to itself.
        if batchMutationDepth == 1 {
            cancelScan(for: .left)
            cancelScan(for: .right)
            await invalidateCurrentPanelDirectorySizes()
            startBatchFlushTimer()
        }
        log.debug("[Scan] batch mutation begin depth=\(batchMutationDepth)")
    }

    func endBatchMutation() async {
        batchMutationDepth = max(batchMutationDepth - 1, 0)
        log.debug("[Scan] batch mutation end depth=\(batchMutationDepth)")
        // One consolidated refresh per panel once the operation finishes, so
        // panels show the final state without per-file rescan thrash.
        guard batchMutationDepth == 0 else { return }
        stopBatchFlushTimer()
        await invalidateCurrentPanelDirectorySizes(throttle: false)
        await refreshFiles(currSide: .left, force: true)
        await refreshFiles(currSide: .right, force: true)
    }

    // MARK: - Lifecycle

    func startMonitoring() {
        setupTimer(for: .left)
        setupTimer(for: .right)

        if leftTimer == nil || rightTimer == nil {
            log.error("[DualDirectoryScanner] Failed to initialize directory timers")
        }

        Task { @MainActor in
            let leftURL = appState.leftURL
            let rightURL = appState.rightURL
            await self.startFSEvents(for: .left, url: leftURL)
            await self.startFSEvents(for: .right, url: rightURL)
        }
    }

    func stopMonitoring() {
        leftTimer?.cancel()
        leftTimer = nil

        rightTimer?.cancel()
        rightTimer = nil

        stopFSEvents(for: .left)
        stopFSEvents(for: .right)
        cancelScan(for: .left)
        cancelScan(for: .right)

        log.info("[DualDirectoryScanner] stopMonitoring: all timers and FSEvents watchers stopped")
    }

    // MARK: - Panel directory updates

    func setRightDirectory(pathStr: String) {
        guard pathStr.hasPrefix("/") else {
            log.error("\(#function) rejected non-absolute path: '\(pathStr)'")
            return
        }

        log.info("\(#function) '\(pathStr)'")

        let url = URL(fileURLWithPath: pathStr)

        startFSEvents(for: .right, url: url)
    }

    func setLeftDirectory(pathStr: String) {
        guard pathStr.hasPrefix("/") else {
            log.error("\(#function) rejected non-absolute path: '\(pathStr)'")
            return
        }

        log.info("\(#function) '\(pathStr)'")

        let url = URL(fileURLWithPath: pathStr)

        startFSEvents(for: .left, url: url)
    }
}
