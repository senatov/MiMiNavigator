// PanelNavigationHistory.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 17.02.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Per-panel navigation history for Back/Forward buttons

import FileModelKit
import Foundation

// MARK: - Per-Panel Navigation History
/// Manages browser-style back/forward navigation for a single panel
@MainActor
@Observable
final class PanelNavigationHistory {

    // Debounced save support
    private var saveTask: Task<Void, Never>? = nil

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(300))
            } catch { return }
            self?.save()
        }
    }
    private let panel: FavPanelSide
    private let userDefaultsKey: String

    /// Stack of visited paths (oldest first, newest last)
    private var history: [URL] = []
    private var snapshots: [String: PanelHistorySnapshot] = [:]

    /// Current position in history (points to current path)
    private var currentIndex: Int = -1 {
        didSet {
            updateNavigationState()
        }
    }

    // MARK: - Navigation State (stored for SwiftUI reactivity)

    private(set) var canGoBack: Bool = false
    private(set) var canGoForward: Bool = false

    private func updateNavigationState() {
        canGoBack = currentIndex > 0
        canGoForward = currentIndex >= 0 && currentIndex < history.count - 1
    }

    var currentPath: URL? {
        guard currentIndex >= 0, currentIndex < history.count else { return nil }
        return history[currentIndex]
    }

    // MARK: - Saved Panel State
    func snapshot(for url: URL) -> PanelHistorySnapshot? {
        snapshots[HistoryPathPolicy.pathString(for: url.standardizedFileURL)]
    }

    func setSnapshot(_ snapshot: PanelHistorySnapshot, for url: URL) {
        let key = HistoryPathPolicy.pathString(for: url.standardizedFileURL)
        guard history.contains(where: { HistoryPathPolicy.pathString(for: $0) == key }) else { return }
        snapshots[key] = snapshot
        scheduleSave()
    }

    func flush() {
        saveTask?.cancel()
        save()
    }

    // MARK: - Init

    init(panel: FavPanelSide, storageKey: String? = nil) {
        self.panel = panel
        self.userDefaultsKey = storageKey ?? "PanelNavigationHistory.\(panel)"
        load()
        log.debug("\(#function) panel=\(panel) loaded \(history.count) entries, currentIndex=\(currentIndex)")
    }

    deinit {
        MainActor.assumeIsolated {
            saveTask?.cancel()
        }
    }

    // MARK: - Navigation

    private func isValidDirectory(_ url: URL) -> Bool {
        HistoryPathPolicy.canOpen(url)
    }

    @discardableResult
    private func pruneHistory(keeping predicate: (URL) -> Bool) -> [Int: Int] {
        let oldHistory = history
        let oldIndex = currentIndex
        var retained: [URL] = []
        var mapping: [Int: Int] = [:]
        for (index, url) in oldHistory.enumerated() where predicate(url) {
            mapping[index] = retained.count
            retained.append(url)
        }
        guard retained.count != oldHistory.count else { return mapping }
        history = retained
        if retained.isEmpty {
            currentIndex = -1
        } else if let mappedIndex = mapping[oldIndex] {
            currentIndex = mappedIndex
        } else {
            currentIndex = min(max(oldIndex, 0), retained.count - 1)
        }
        pruneSnapshots()
        updateNavigationState()
        scheduleSave()
        log.info("[History] panel=\(panel) pruned \(oldHistory.count - retained.count) unavailable entries")
        return mapping
    }

    private func pruneUnavailableDirectories() -> [Int: Int] {
        pruneHistory { HistoryPathPolicy.shouldRetain($0) }
    }

    @discardableResult
    private func go(_ direction: Int) -> URL? {
        let oldHistory = history
        let oldIndex = currentIndex
        let mapping = pruneUnavailableDirectories()
        guard oldIndex >= 0 else { return nil }
        var candidateIndex = oldIndex + direction
        while candidateIndex >= 0 && candidateIndex < oldHistory.count {
            let candidate = oldHistory[candidateIndex]
            if let newIndex = mapping[candidateIndex], HistoryPathPolicy.canOpen(candidate) {
                currentIndex = newIndex
                scheduleSave()
                let path = history[newIndex]
                log.info("[History] panel=\(panel) → \(path) index=\(currentIndex)")
                return path
            }
            candidateIndex += direction
        }
        updateNavigationState()
        return nil
    }

    /// Navigate to a new path (called when user enters a directory)
    func navigateTo(_ url: URL, record: Bool = true) {
        let normalized = url.standardizedFileURL

        guard isValidDirectory(normalized) else {
            log.warning("[History] skip invalid path: \(normalized.path)")
            return
        }

        log.debug("\(#function) panel=\(panel) path=\(normalized.path) currentIndex=\(currentIndex) historyCount=\(history.count)")

        // A redundant visit must not erase the forward path.
        if currentPath == normalized {
            log.debug("\(#function) panel=\(panel) skip duplicate current: \(normalized)")
            return
        }
        if currentIndex < history.count - 1 {
            log.debug("\(#function) truncating forward history from index \(currentIndex + 1)")
            history = Array(history.prefix(currentIndex + 1))
            pruneSnapshots()
            updateNavigationState()
        }

        if record {
            history.append(normalized)
            currentIndex = history.count - 1

            let maxEntries = 256
            if history.count > maxEntries {
                let removeCount = history.count - maxEntries
                history.removeFirst(removeCount)
                currentIndex -= removeCount
            }
            pruneSnapshots()

            scheduleSave()
        }
        if record {
            log.info(
                "\(#function) panel=\(panel) added: \(normalized.path.components(separatedBy: "/").suffix(3).joined(separator: "/")) index=\(currentIndex)/\(history.count)"
            )
        } else {
            log.debug("\(#function) panel=\(panel) navigated (no record): \(normalized.path)")
        }
    }

    /// Go back in history, returns path to navigate to
    @discardableResult
    func goBack() -> URL? {
        go(-1)
    }

    /// Go forward in history, returns path to navigate to
    @discardableResult
    func goForward() -> URL? {
        go(1)
    }

    /// Get back history for dropdown menu
    func getBackHistory(limit: Int = 10) -> [URL] {
        _ = pruneUnavailableDirectories()
        guard currentIndex > 0 else { return [] }
        let candidates = history.prefix(currentIndex).filter { HistoryPathPolicy.canOpen($0) }
        return Array(candidates.suffix(limit).reversed())
    }

    // MARK: - Local Return Target
    static func canRestoreLocal(_ url: URL) -> Bool {
        guard url.isFileURL, !AppState.isRemotePath(url), StatePersistence.isRestorablePanelPath(url.path),
              !AppState.isAppManagedNetworkMountPath(url), AppState.isExistingDirectory(url.path) else { return false }
        return FileManager.default.isReadableFile(atPath: url.path)
    }

    // MARK: - Skip Remote and Missing History Entries
    func nearestLocalDirectory() -> URL? {
        _ = pruneUnavailableDirectories()
        if let currentPath, Self.canRestoreLocal(currentPath) { return currentPath }
        return nearestPreviousEntry { Self.canRestoreLocal($0) }
    }

    // MARK: - Nearest Previous Entry
    func nearestPreviousEntry(matching predicate: (URL) -> Bool) -> URL? {
        _ = pruneUnavailableDirectories()
        guard currentIndex > 0 else { return nil }
        var index = currentIndex - 1
        while index >= 0 {
            let candidate = history[index]
            if HistoryPathPolicy.canOpen(candidate) && predicate(candidate) {
                currentIndex = index
                scheduleSave()
                log.info("[History] panel=\(panel) nearest previous → \(candidate.path) index=\(currentIndex)")
                return candidate
            }
            index -= 1
        }
        return nil
    }

    /// Get forward history for dropdown menu
    func getForwardHistory(limit: Int = 10) -> [URL] {
        _ = pruneUnavailableDirectories()
        guard currentIndex >= 0, currentIndex < history.count - 1 else { return [] }
        return Array(history.suffix(from: currentIndex + 1).filter { HistoryPathPolicy.canOpen($0) }.prefix(limit))
    }

    // MARK: - Cache Context
    func recentContextPaths(limit: Int = 6) -> [URL] {
        _ = pruneUnavailableDirectories()
        guard currentIndex >= 0, !history.isEmpty else { return [] }
        let start = max(0, currentIndex - limit)
        let end = min(history.count, currentIndex + limit + 1)
        return history[start..<end].filter { HistoryPathPolicy.canOpen($0) }
    }

    // MARK: - Recent Directories
    func recentDirectories(limit: Int = 4) -> [URL] {
        _ = pruneUnavailableDirectories()
        var seen = Set<String>()
        let uniqueDirectories = history.reversed().filter { url in
            HistoryPathPolicy.canOpen(url) && seen.insert(HistoryPathPolicy.pathString(for: url.standardizedFileURL)).inserted
        }
        return Array(uniqueDirectories.prefix(limit))
    }

    /// Jump to specific path in history (for dropdown menu)
    func jumpTo(_ url: URL) -> Bool {
        let normalized = url.standardizedFileURL
        _ = pruneUnavailableDirectories()
        guard let idx = history.firstIndex(where: { $0.standardizedFileURL == normalized }),
              HistoryPathPolicy.canOpen(history[idx]) else { return false }
        currentIndex = idx
        save()
        log.debug("\(#function) panel=\(panel) jumped to index=\(idx)")
        return true
    }

    func remove(url: URL) {
        let key = HistoryPathPolicy.pathString(for: url.standardizedFileURL)
        _ = pruneHistory { HistoryPathPolicy.pathString(for: $0.standardizedFileURL) != key }
    }

    // MARK: - Persistence

    private func save() {
        let data: [String: Any] = [
            "history": history.map { HistoryPathPolicy.pathString(for: $0) },
            "currentIndex": currentIndex,
            "snapshots": (try? JSONEncoder().encode(snapshots).base64EncodedString()) ?? "",
        ]
        MiMiDefaults.shared.set(data, forKey: userDefaultsKey)
    }

    private func load() {
        guard let data = MiMiDefaults.shared.dictionary(forKey: userDefaultsKey),
            let hist = data["history"] as? [String],
            let idx = data["currentIndex"] as? Int
        else {
            return
        }
        let loadedEntries = hist.enumerated().compactMap { index, path -> (Int, URL)? in
            let url = HistoryPathPolicy.url(from: path)
            return HistoryPathPolicy.shouldRetain(url) ? (index, url) : nil
        }
        history = loadedEntries.map { $0.1 }
        let snapshotData = (data["snapshots"] as? String).flatMap { Data(base64Encoded: $0) }
            ?? data["snapshots"] as? Data
        if let snapshotData {
            snapshots = (try? JSONDecoder().decode([String: PanelHistorySnapshot].self, from: snapshotData)) ?? [:]
            pruneSnapshots()
        }

        // Adjust index if needed
        if history.isEmpty {
            currentIndex = -1
        } else if let restoredIndex = loadedEntries.firstIndex(where: { $0.0 == idx }) {
            currentIndex = restoredIndex
        } else {
            currentIndex = history.count - 1
        }
        updateNavigationState()
        if loadedEntries.count != hist.count { save() }
    }

    private func pruneSnapshots() {
        let retained = Set(history.map { HistoryPathPolicy.pathString(for: $0) })
        snapshots = snapshots.filter { retained.contains($0.key) }
    }

    /// Clear history (for testing or reset)
    func clear() {
        history.removeAll()
        snapshots.removeAll()
        currentIndex = -1
        save()
    }
}
