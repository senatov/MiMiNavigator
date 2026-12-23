//
//  AppState+Update.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 24.03.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//

import FileModelKit
import Foundation

// MARK: - Path Updates
extension AppState {

    // MARK: - Local History Restoration
    private func resolvedRestoreLocalURL(for panel: FavPanelSide) -> URL {
        let history = navigationHistory(for: panel)
        if let previous = history.nearestLocalDirectory() { return previous }
        let saved = self[panel: panel].savedLocalURL
        let target = saved.flatMap { PanelNavigationHistory.canRestoreLocal($0) ? $0 : nil }
            ?? FileManager.default.homeDirectoryForCurrentUser
        history.navigateTo(target)
        return target
    }

    private func clearDisplayedFiles(for panel: FavPanelSide) {
        if panel == .left {
            displayedLeftFiles = []
        } else {
            displayedRightFiles = []
        }
    }

    // MARK: - Track actual directory changes independently for each panel
    private func setPanelURL(_ url: URL, for panel: FavPanelSide) {
        guard self.url(for: panel) != url else { return }
        if panel == .left {
            leftURL = url
        } else {
            rightURL = url
        }
        selectionsHistory.scheduleVisit(to: url, on: panel, delay: UserPreferences.shared.snapshot.historyDelay) { [weak self] in
            guard let self else { return false }
            return self.url(for: panel) == url && self[panel: panel].listingFailure == nil
        }
    }

    private func clearSavedLocalURL(for panel: FavPanelSide) {
        self[panel: panel].savedLocalURL = nil
    }

    private func updateTabPath(_ url: URL, for panel: FavPanelSide) {
        let state = archiveState(for: panel)
        if state.isInsideArchive, let archiveURL = state.archiveURL {
            tabManager(for: panel).updateActiveTabForArchive(extractedURL: url, archiveURL: archiveURL)
        } else {
            tabManager(for: panel).updateActiveTabPath(url)
        }
    }

    func updatePath(_ pathString: String, for panel: FavPanelSide) {
        updatePath(Self.url(fromPathString: pathString), for: panel)
    }

    func updateKnownDirectoryPath(_ url: URL, for panel: FavPanelSide, displayPath: String? = nil) {
        applyPathUpdate(url.standardizedFileURL, isDir: true, for: panel, displayPath: displayPath)
    }

    func updatePath(_ newURL: URL, for panel: FavPanelSide) {
        // guard: mangled remote URL wrapped in fileURLWithPath — bail early
        if Self.isRemotePath(newURL) && newURL.scheme == "file" {
            log.warning("\(#function) mangled remote URL detected: \(newURL.absoluteString) — skipping local update")
            return
        }
        let currentURL = url(for: panel)
        guard !PathUtils.areEqual(currentURL, newURL) else { return }

        // Remote URLs: apply synchronously — no filesystem check needed,
        // ensures URL is set before refreshRemoteFiles() reads it
        if Self.isRemotePath(newURL) {
            applyPathUpdate(newURL, isDir: true, for: panel)
            return
        }

        // Local paths: fileExists/isDirectory can block on NAS/SMB — run off MainActor.
        // IMPORTANT: capture isNavigatingFromHistory NOW — the flag may be cleared
        // by the caller's defer before this fire-and-forget Task executes,
        // causing forward history to be truncated on Back/Forward nav.
        let historyNav = isNavigatingFromHistory
        Task {
            let (normalizedURL, isDir) = await Self.resolveURLOffMainActor(newURL)
            await MainActor.run {
                let saved = self.isNavigatingFromHistory
                self.isNavigatingFromHistory = historyNav
                self.applyPathUpdate(normalizedURL, isDir: isDir, for: panel)
                self.isNavigatingFromHistory = saved
            }
        }
    }

    /// fileExists + isDirectory check off MainActor — never blocks UI on slow volumes.
    /// Remote URLs skip filesystem check entirely — always treated as directories.
    nonisolated private static func resolveURLOffMainActor(_ url: URL) async -> (URL, Bool) {
        // Remote URLs: skip FileManager (it can't resolve them), treat as dir
        if isRemotePath(url) { return (url, true) }
        return
            await Task.detached(priority: .userInitiated) {
                var isDirCheck: ObjCBool = false
                if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirCheck),
                    !isDirCheck.boolValue
                {
                    log.debug("resolveURLOffMainActor: file → parent dir: \(url.path)")
                    return (url.deletingLastPathComponent(), false)
                }
                var isDir: ObjCBool = false
                let exists = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
                return (url, exists && isDir.boolValue)
            }
            .value
    }

    /// Apply resolved path — pure MainActor UI update, no IO
    private func applyPathUpdate(_ normalizedURL: URL, isDir: Bool, for panel: FavPanelSide, displayPath: String? = nil) {
        log.debug("\(#function) \(panel) → \(normalizedURL.path) isDir=\(isDir)")
        self[panel: panel].listingFailure = nil
        self[panel: panel].parentHighlighted = false
        focusedPanel = panel
        updateTabPath(normalizedURL, for: panel)
        if let displayPath {
            self[panel: panel].breadcrumbDisplayPath = displayPath
        } else if let preserved = PathEnvironmentResolver.symbolicPath(
            forResolvedPath: normalizedURL.path,
            preserving: self[panel: panel].breadcrumbDisplayPath
        ) {
            self[panel: panel].breadcrumbDisplayPath = preserved
        } else {
            self[panel: panel].breadcrumbDisplayPath = nil
        }
        if !isNavigatingFromHistory {
            // Remote paths are always directory-like — record regardless of isDir flag
            if isDir || Self.isRemotePath(normalizedURL) {
                navigationHistory(for: panel).navigateTo(normalizedURL)
            }
        }
        let panelURL = url(for: panel)
        // Save local path before switching to remote — but only if it's a real user directory
        // (not root "/", not empty, not already remote). This is the restore point on disconnect.
        if Self.isRemotePath(normalizedURL) && !Self.isRemotePath(panelURL) {
            let p = panelURL.path
            let isRealLocalDir = !p.isEmpty && p != "/" && p != "/private"
            if isRealLocalDir {
                self[panel: panel].savedLocalURL = panelURL
                log.debug("\(#function) saved local URL for \(panel): \(p)")
            } else {
                // Fall back to home directory if panel was at root
                let home = FileManager.default.homeDirectoryForCurrentUser
                self[panel: panel].savedLocalURL = home
                log.debug("\(#function) panel was at root, saved home instead: \(home.path)")
            }
        }
        setPanelURL(normalizedURL, for: panel)
        // NOTE: Do NOT set selectedFile here — displayedFiles still contains stale data
        // from the previous directory. Selection is handled by refreshFiles() after scan completes.
    }

    func restoreLocalPath(for panel: FavPanelSide) async {
        let localURL = resolvedRestoreLocalURL(for: panel)
        let localPath = localURL.path

        log.info("[AppState] restoring local path \(panel): \(localPath)")

        // 1. Clear stale remote rows first.
        clearDisplayedFiles(for: panel)
        setSelectedFile(nil, for: panel)
        self[panel: panel].filterQuery = ""
        self[panel: panel].parentHighlighted = false
        unmarkAll(on: panel)
        self[panel: panel].breadcrumbDisplayPath = nil
        self[panel: panel].listingFailure = nil

        // 2. Switch panel URL state back to local without re-entering remote-specific flow.
        setPanelURL(localURL, for: panel)
        updateTabPath(localURL, for: panel)
        clearSavedLocalURL(for: panel)

        // 3. Refresh scanner state for the restored local path.
        await scanner.clearCooldown(for: panel)
        await setScannerDirectoryAndRefresh(localPath, for: panel, force: true)
        log.info("[AppState] restored local directory on \(panel): \(localPath)")
    }
}
