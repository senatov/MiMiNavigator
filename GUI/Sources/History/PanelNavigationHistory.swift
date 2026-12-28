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
        canGoForward = currentIndex < history.count - 1
    }

    var currentPath: URL? {
        guard currentIndex >= 0, currentIndex < history.count else { return nil }
        return history[currentIndex]
    }

    // MARK: - Saved Panel State
    func snapshot(for url: URL) -> PanelHistorySnapshot? {
        snapshots[AppState.pathString(for: url.standardizedFileURL)]
    }

    func setSnapshot(_ snapshot: PanelHistorySnapshot, for url: URL) {
        let key = AppState.pathString(for: url.standardizedFileURL)
        guard history.contains(where: { AppState.pathString(for: $0) == key }) else { return }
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
        if AppState.isRemotePath(url) {
            return true
        }
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
            && isDir.boolValue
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
        log.debug("\(#function) panel=\(panel) canGoBack=\(canGoBack) currentIndex=\(currentIndex) historyCount=\(history.count)")

        guard canGoBack else {
            log.debug("\(#function) panel=\(panel) cannot go back")
            return nil
        }

        currentIndex -= 1
        scheduleSave()

        let path = history[currentIndex]
        log.info("\(#function) panel=\(panel) → \(path) index=\(currentIndex)")
        return path
    }

    /// Go forward in history, returns path to navigate to
    @discardableResult
    func goForward() -> URL? {
        log.debug(
            "\(#function) panel=\(panel) canGoForward=\(canGoForward) currentIndex=\(currentIndex) historyCount=\(history.count)")

        guard canGoForward else {
            log.debug("\(#function) panel=\(panel) cannot go forward")
            return nil
        }

        currentIndex += 1
        scheduleSave()

        let path = history[currentIndex]
        log.info("\(#function) panel=\(panel) → \(path) index=\(currentIndex)")
        return path
    }

    /// Get back history for dropdown menu
    func getBackHistory(limit: Int = 10) -> [URL] {
        guard currentIndex > 0 else { return [] }
        let start = max(0, currentIndex - limit)
        return Array(history[start..<currentIndex].reversed())
    }

    // MARK: - Local Return Target
    static func canRestoreLocal(_ url: URL) -> Bool {
        guard url.isFileURL, !AppState.isRemotePath(url), StatePersistence.isRestorablePanelPath(url.path),
              !AppState.isAppManagedNetworkMountPath(url), AppState.isExistingDirectory(url.path) else { return false }
        return FileManager.default.isReadableFile(atPath: url.path)
    }

    // MARK: - Skip Remote and Missing History Entries
    func nearestLocalDirectory() -> URL? {
        if let currentPath, Self.canRestoreLocal(currentPath) { return currentPath }
        return nearestPreviousEntry { Self.canRestoreLocal($0) }
    }

    // MARK: - Nearest Previous Entry
    func nearestPreviousEntry(matching predicate: (URL) -> Bool) -> URL? {
        guard currentIndex > 0 else { return nil }
        var index = currentIndex - 1
        while index >= 0 {
            let candidate = history[index]
            if predicate(candidate) {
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
        guard currentIndex < history.count - 1 else { return [] }
        let end = min(history.count, currentIndex + 1 + limit)
        return Array(history[(currentIndex + 1)..<end])
    }

    // MARK: - Cache Context
    func recentContextPaths(limit: Int = 6) -> [URL] {
        guard currentIndex >= 0, !history.isEmpty else { return [] }
        let start = max(0, currentIndex - limit)
        let end = min(history.count, currentIndex + limit + 1)
        return Array(history[start..<end])
    }

    // MARK: - Recent Directories
    func recentDirectories(limit: Int = 4) -> [URL] {
        var seen = Set<String>()
        let uniqueDirectories = history.reversed().filter {
            seen.insert(AppState.pathString(for: $0.standardizedFileURL)).inserted
        }
        return Array(uniqueDirectories.prefix(limit))
    }

    /// Jump to specific path in history (for dropdown menu)
    func jumpTo(_ url: URL) -> Bool {
        let normalized = url.standardizedFileURL
        if let idx = history.firstIndex(where: { $0.standardizedFileURL == normalized }) {
            currentIndex = idx
            save()
            log.debug("\(#function) panel=\(panel) jumped to index=\(idx)")
            return true
        }
        return false
    }

    // MARK: - Persistence

    private func save() {
        let data: [String: Any] = [
            "history": history.map { AppState.pathString(for: $0) },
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
            let url = AppState.url(fromPathString: path)
            if AppState.isRemotePath(url) {
                return (index, url)
            }
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue {
                return (index, url)
            }
            return nil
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
    }

    private func pruneSnapshots() {
        let retained = Set(history.map { AppState.pathString(for: $0) })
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
