// AppState+Selection.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 11.03.2026.
// Copyright © 2025-2026 Senatov. All rights reserved.
// Description: Core selection operations — uses PanelState via panel subscript.

import FileModelKit
import Foundation

// MARK: - Selection Operations
extension AppState {

    private static let maxRememberedSelectionDirectories = 10

    func select(_ file: CustomFile, on panel: FavPanelSide) {
        selectionManager?.select(file, on: panel)
    }

    func selectFileByName(_ name: String, on panel: FavPanelSide) {
        let files = displayedFiles(for: panel)
        if let match = files.first(where: { $0.nameStr == name }) {
            log.info("[Selection] selectFileByName found '\(name)' on \(panel)")
            setSelectedFile(match, for: panel)
        } else {
            log.warning("[Selection] selectFileByName FAILED: '\(name)' not found on \(panel)")
        }
    }

    // MARK: - Restore a file in the visible panel snapshot
    func selectFileByURL(_ url: URL, on panel: FavPanelSide, source: StaticString = #function) {
        let normalized = url.standardizedFileURL
        let files = displayedFiles(for: panel)
        if let match = files.first(where: { $0.urlValue.standardizedFileURL == normalized }) {
            log.info("[Selection] selectFileByURL found '\(match.nameStr)' on \(panel)")
            setSelectedFile(match, for: panel)
        } else {
            let state = self[panel: panel]
            let total = panel == .left ? displayedLeftFiles.count : displayedRightFiles.count
            let filtered = !state.filterQuery.trimmingCharacters(in: .whitespaces).isEmpty
            log.warning(
                "[Selection] selectFileByURL missed source=\(source) panel=\(panel) version=\(state.filesVersion) "
                    + "loading=\(isLoading(panel)) filtered=\(filtered) visible=\(files.count) total=\(total) local=\(url.isFileURL)"
            )
        }
    }

    func rememberSelection(_ selected: CustomFile, on panel: FavPanelSide) {
        guard !selected.isParentEntry, selected.nameStr != ".." else { return }
        let directoryPath = path(for: panel)
        guard !directoryPath.isEmpty else { return }
        rememberSelectionURL(selected.urlValue, in: directoryPath, on: panel)
    }

    // MARK: - Bound Selection History for Direct and Snapshot Navigation
    func rememberSelectionURL(_ url: URL?, in directoryPath: String, on panel: FavPanelSide) {
        directorySelectionRestore[panel, default: [:]][directoryPath] = url?.standardizedFileURL
        var order = directorySelectionRestoreOrder[panel, default: []]
        order.removeAll { $0 == directoryPath }
        if url != nil { order.append(directoryPath) }
        while order.count > Self.maxRememberedSelectionDirectories {
            let removedPath = order.removeFirst()
            directorySelectionRestore[panel]?.removeValue(forKey: removedPath)
        }
        directorySelectionRestoreOrder[panel] = order
    }

    func rememberCurrentSelection(for panel: FavPanelSide) {
        guard let selected = self[panel: panel].selectedFile else { return }
        rememberSelection(selected, on: panel)
    }

    // MARK: - Restore Only From the Requested Directory Snapshot
    func restoreRememberedSelection(in directoryPath: String, on panel: FavPanelSide) {
        guard let url = directorySelectionRestore[panel]?[directoryPath],
              PathUtils.areEqual(path(for: panel), directoryPath) else { return }
        let target = url.standardizedFileURL
        if let match = displayedFiles(for: panel).first(where: { $0.urlValue.standardizedFileURL == target }) {
            setSelectedFile(match, for: panel)
            return
        }
        guard !isLoading(panel), self[panel: panel].filterQuery.isEmpty else { return }
        rememberSelectionURL(nil, in: directoryPath, on: panel)
        log.debug("[Selection] expired missing remembered entry panel=\(panel)")
    }

    func refreshAndSelect(name: String, on panel: FavPanelSide) async {
        log.info("[Selection] refreshAndSelect: name='\(name)' panel=\(panel)")
        await refreshFiles(for: panel, force: true)
        selectFileByName(name, on: panel)
    }


    /// After rename: update file in-place, re-sort, select — no full rescan needed.
    /// This preserves scroll position because the displayed array is mutated, not replaced.
    func selectAfterRename(oldFile: CustomFile, newName: String, newURL: URL, on panel: FavPanelSide) {
        log.info("[Selection] selectAfterRename: '\(oldFile.nameStr)' → '\(newName)' panel=\(panel)")
        if AppState.isAppManagedNetworkMountPath(newURL) {
            log.info("[Selection] selectAfterRename app-managed mount — force refresh to preserve remote item type")
            Task { await refreshAndSelect(name: newName, on: panel) }
            return
        }
        var files = displayedFiles(for: panel)
        if let idx = files.firstIndex(where: { $0.id == oldFile.id || $0.pathStr == oldFile.pathStr }) {
            // create updated file entry from filesystem
            let keys: Set<URLResourceKey> = [
                .isDirectoryKey, .isSymbolicLinkKey, .isAliasFileKey,
                .fileSizeKey, .contentModificationDateKey, .fileSecurityKey,
                .directoryEntryCountKey, .creationDateKey,
                .contentAccessDateKey, .addedToDirectoryDateKey
            ]
            if let rv = try? newURL.resourceValues(forKeys: keys) {
                let updated = CustomFile(url: newURL, resourceValues: rv)
                // carry over cached sizes from old object
                updated.cachedDirectorySize = files[idx].cachedDirectorySize
                updated.cachedShallowSize = files[idx].cachedShallowSize
                updated.sizeIsExact = files[idx].sizeIsExact
                updated.cachedAppSize = files[idx].cachedAppSize
                updated.sizeVersion = files[idx].sizeVersion
                files[idx] = updated
            } else {
                files.remove(at: idx)
            }
            // re-sort and publish
            let sorted = FileSortingService.sort(files, by: sortKey, bDirection: bSortAscending)
            if panel == .left {
                displayedLeftFiles = sorted
            } else {
                displayedRightFiles = sorted
            }
            // select the renamed file
            selectFileByName(newName, on: panel)
            log.info("[Selection] selectAfterRename done — in-place update, no rescan")
        } else {
            log.warning("[Selection] selectAfterRename: old file not found, falling back to full refresh")
            Task { await refreshAndSelect(name: newName, on: panel) }
        }
    }

    func refreshAndSelectAfterRemoval(removedFiles: [CustomFile], on panel: FavPanelSide) async {
        log.debug("[REFRESH] ⏱ START refreshAndSelectAfterRemoval panel=\(panel), removedCount=\(removedFiles.count)")
        
        let oldFiles = displayedFiles(for: panel)
        log.debug("[REFRESH] oldFiles.count=\(oldFiles.count)")
        
        let removedNames = Set(removedFiles.map { $0.nameStr })
        var lastRemovedIndex = 0
        for (index, file) in oldFiles.enumerated() where removedNames.contains(file.nameStr) {
            lastRemovedIndex = index
        }
        log.debug("[REFRESH] lastRemovedIndex=\(lastRemovedIndex)")
        
        // Use force=true to bypass cooldown after file operations
        log.debug("[REFRESH] ⏱ calling refreshFiles(force: true)...")
        let startRefresh = CFAbsoluteTimeGetCurrent()
        await refreshFiles(for: panel, force: true)
        let refreshElapsed = CFAbsoluteTimeGetCurrent() - startRefresh
        log.debug("[REFRESH] ⏱ refreshFiles done in \(String(format: "%.3f", refreshElapsed))s")
        
        let newFiles = displayedFiles(for: panel)
        log.debug("[REFRESH] newFiles.count=\(newFiles.count)")
        
        guard !newFiles.isEmpty else {
            log.debug("[REFRESH] newFiles is empty (dir now empty), skipping selection")
            return
        }
        var targetIndex = min(lastRemovedIndex, newFiles.count - 1)
        if newFiles[targetIndex].isParentEntry && targetIndex + 1 < newFiles.count { targetIndex += 1 }
        log.debug("[REFRESH] selecting file at index=\(targetIndex): \(newFiles[targetIndex].nameStr)")
        setSelectedFile(newFiles[targetIndex], for: panel)
        log.debug("[REFRESH] ⏱ END refreshAndSelectAfterRemoval")
    }

    func clearSelection(on panel: FavPanelSide) { selectionManager?.clearSelection(on: panel) }

    func clearFileSelection() {
        setSelectedFile(nil, for: focusedPanel)
    }

    func toggleFocus() {
        focusedPanel = focusedPanel == .left ? .right : .left
        ensureSelectionOnFocusedPanel()
    }

    func ensureSelectionOnFocusedPanel() {
        let panel = focusedPanel
        guard self[panel: panel].selectedFile == nil else { return }
        let files = panel == .left ? displayedLeftFiles : displayedRightFiles
        if let first = files.first(where: { !$0.isParentEntry }) {
            setSelectedFile(first, for: panel)
        }
    }

    func selectionMove(by step: Int) { selectionManager?.moveSelection(by: step) }
    func selectionMoveToEdge(top: Bool) { selectionManager?.moveToEdge(top: top) }
}
