// SelectionsHistory.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 03.08.2024.
//  Copyright © 2024-2026 Senatov. All rights reserved.
//  Description: Navigation history with JSON file persistence (~/.mimi/mimi_history.json).

import FileModelKit
import Foundation

// MARK: - Recent History Selection
struct RecentHistorySelection: Identifiable, Equatable {
    let url: URL
    let addedAt: Date
    var snapshot: PanelHistorySnapshot? = nil
    var id: String { "\(url.absoluteString)|\(addedAt.timeIntervalSinceReferenceDate)" }
    var path: String { AppState.pathString(for: url) }
}

// MARK: - SelectionsHistory
@MainActor
@Observable
final class SelectionsHistory {
    @ObservationIgnored
    private var backStack: [URL] = []
    @ObservationIgnored
    private var forwardStack: [URL] = []
    private(set) var current: URL?
    private(set) var canGoBack: Bool = false
    private(set) var canGoForward: Bool = false
    private var recentSelections: [RecentHistorySelection] = []
    private static let maxEntries = 255
    // MARK: - JSON file path
    @ObservationIgnored
    private static let historyFileURL: URL = {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".mimi", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("mimi_history.json")
    }()
    // MARK: - Codable DTO
    private struct HistoryDTO: Codable {
        var backStack: [String]
        var forwardStack: [String]
        var current: String?
        var recentSelections: [String]
        var recentSelectionEntries: [RecentSelectionDTO]?
    }

    private struct RecentSelectionDTO: Codable {
        var path: String
        var addedAt: Date
        var snapshot: PanelHistorySnapshot?
    }

    // MARK: - Path helpers
    private static func ensureHistoryDirectoryExists() {
        let directoryURL = historyFileURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        } catch {
            log.error("[SelectionsHistory] failed to create history directory: \(error.localizedDescription)")
        }
    }

    private static func makeFileURL(from path: String) -> URL {
        if let url = URL(string: path), AppState.isRemotePath(url) { return url }
        return URL(filePath: path, directoryHint: .inferFromPath, relativeTo: nil)
    }

    private static func isAvailableDirectory(_ url: URL) -> Bool {
        guard url.isFileURL else { return true }
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    private static func historyKey(for url: URL) -> String {
        if !url.isFileURL { return url.absoluteString }
        let path = url.standardizedFileURL.path
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }
    // MARK: - Init
    init() {
        Self.ensureHistoryDirectoryExists()
        loadFromDisk()
        log.info("[SelectionsHistory] loaded \(recentSelections.count) recent, back=\(backStack.count), fwd=\(forwardStack.count)")
    }
    @ObservationIgnored private var pendingVisits: [FavPanelSide: Task<Void, Never>] = [:]

    // MARK: - Record a directory only after an uninterrupted visit
    func scheduleVisit(to url: URL, on panel: FavPanelSide, delay: Int, stillOpen: @escaping @MainActor () -> Bool) {
        pendingVisits.removeValue(forKey: panel)?.cancel()
        let arrived = Date()
        let deadline = ContinuousClock.now.advanced(by: .seconds(delay))
        pendingVisits[panel] = Task { [weak self] in
            do {
                try await Task.sleep(until: deadline, clock: .continuous)
            } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.pendingVisits[panel] = nil
            guard stillOpen() else { return }
            self.visit(url, recordHistory: false, arrived: arrived)
        }
    }

    // MARK: - Core visit logic
    private func visit(_ url: URL, recordHistory: Bool, arrived: Date = Date()) {
        let normalized = url.standardizedFileURL
        guard Self.isAvailableDirectory(normalized) else { return }
        if recordHistory && current?.standardizedFileURL == normalized { return }
        if recordHistory {
            guard normalized.hasDirectoryPath else { return }
            if let current, backStack.last != current {
                backStack.append(current)
            }
            forwardStack.removeAll()
            trimHistory()
        }
        let key = Self.historyKey(for: normalized)
        let previousSnapshot = recentSelections.first {
            Self.historyKey(for: $0.url) == key
        }?.snapshot
        recentSelections.removeAll {
            Self.historyKey(for: $0.url) == key
        }
        recentSelections.insert(RecentHistorySelection(url: normalized, addedAt: arrived, snapshot: previousSnapshot), at: 0)
        if recentSelections.count > Self.maxEntries {
            recentSelections.removeLast()
        }
        current = normalized
        updateNavigationState()
        saveToDisk()
    }
    // MARK: - Navigate
    func navigate(to url: URL) {
        visit(url, recordHistory: true)
    }
    // MARK: - Back
    func goBack() -> URL? {
        guard let prev = backStack.popLast() else { return nil }
        if let current { forwardStack.append(current) }
        current = prev
        updateNavigationState()
        saveToDisk()
        return prev
    }
    // MARK: - Forward
    func goForward() -> URL? {
        guard let next = forwardStack.popLast() else { return nil }
        if let current { backStack.append(current) }
        current = next
        updateNavigationState()
        saveToDisk()
        return next
    }
    // MARK: - History lists for UI
    func getBackHistory(limit: Int = 10) -> [URL] {
        Array(backStack.suffix(limit).reversed())
    }
    func getForwardHistory(limit: Int = 10) -> [URL] {
        Array(forwardStack.suffix(limit))
    }
    // MARK: - Recent selections (all entries, no limit)
    func getRecentSelections() -> [URL] {
        recentSelections.map(\.url)
    }
    // MARK: - Recent selection items
    func getRecentSelectionItems() -> [RecentHistorySelection] {
        recentSelections
    }
    // MARK: - Saved Panel State
    func snapshot(for url: URL) -> PanelHistorySnapshot? {
        recentSelections.first { Self.historyKey(for: $0.url) == Self.historyKey(for: url) }?.snapshot
    }

    func setSnapshot(_ snapshot: PanelHistorySnapshot, for url: URL) {
        guard let index = recentSelections.firstIndex(where: {
            Self.historyKey(for: $0.url) == Self.historyKey(for: url)
        }) else { return }
        recentSelections[index].snapshot = snapshot
        saveToDisk()
    }
    // MARK: - Clean Recent Selections
    func cleanRecentSelections() {
        guard sanitizePersistedHistory() else { return }
        saveToDisk()
    }
    // MARK: - Remove entry
    func remove(_ item: RecentHistorySelection) {
        recentSelections.removeAll { $0.id == item.id }
        saveToDisk()
    }
    // MARK: - Trim
    private func trimHistory() {
        if backStack.count > Self.maxEntries {
            backStack.removeFirst(backStack.count - Self.maxEntries)
        }
    }
    // MARK: - Update Navigation State
    private func updateNavigationState() {
        canGoBack = !backStack.isEmpty
        canGoForward = !forwardStack.isEmpty
    }
    // MARK: - Clear
    func clear() {
        for task in pendingVisits.values { task.cancel() }
        pendingVisits.removeAll()
        backStack.removeAll()
        forwardStack.removeAll()
        recentSelections.removeAll()
        current = nil
        updateNavigationState()
        saveToDisk()
    }
    // MARK: - Save to JSON
    private func saveToDisk() {
        Self.ensureHistoryDirectoryExists()
        let dto = HistoryDTO(
            backStack: backStack.map { AppState.pathString(for: $0) },
            forwardStack: forwardStack.map { AppState.pathString(for: $0) },
            current: current.map { AppState.pathString(for: $0) },
            recentSelections: recentSelections.map { AppState.pathString(for: $0.url) },
            recentSelectionEntries: recentSelections.map { item in
                RecentSelectionDTO(path: AppState.pathString(for: item.url), addedAt: item.addedAt,
                                   snapshot: item.snapshot)
            }
        )
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(dto)
            try data.write(to: Self.historyFileURL, options: .atomic)
        } catch {
            log.error("[SelectionsHistory] save failed: \(error.localizedDescription)")
        }
    }
    // MARK: - Load from JSON
    private func loadFromDisk() {
        Self.ensureHistoryDirectoryExists()

        let fileURL = Self.historyFileURL
        do {
            let data = try Data(contentsOf: fileURL)
            let dto = try JSONDecoder().decode(HistoryDTO.self, from: data)
            backStack = dto.backStack.map(Self.makeFileURL(from:))
            forwardStack = dto.forwardStack.map(Self.makeFileURL(from:))
            current = dto.current.map(Self.makeFileURL(from:))
            if let entries = dto.recentSelectionEntries {
                recentSelections = entries.map { entry in
                    RecentHistorySelection(url: Self.makeFileURL(from: entry.path), addedAt: entry.addedAt,
                                           snapshot: entry.snapshot)
                }
            } else {
                recentSelections = dto.recentSelections.map { path in
                    RecentHistorySelection(url: Self.makeFileURL(from: path), addedAt: Date())
                }
            }
            let didSanitize = sanitizePersistedHistory()
            updateNavigationState()
            if didSanitize { saveToDisk() }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            saveToDisk()
        } catch {
            log.error("[SelectionsHistory] load failed: \(error.localizedDescription)")
            backStack.removeAll()
            forwardStack.removeAll()
            recentSelections.removeAll()
            current = nil
            updateNavigationState()
            saveToDisk()
        }
    }
    // MARK: - Sanitize Persisted History
    private func sanitizePersistedHistory() -> Bool {
        let originalRecent = recentSelections
        let originalBack = backStack
        let originalForward = forwardStack
        backStack = backStack.filter(Self.isAvailableDirectory)
        forwardStack = forwardStack.filter(Self.isAvailableDirectory)
        var seen = Set<String>()
        recentSelections = recentSelections
            .filter { Self.isAvailableDirectory($0.url) }
            .sorted { $0.addedAt > $1.addedAt }
            .filter { item in
                seen.insert(Self.historyKey(for: item.url)).inserted
            }
        if recentSelections.count > Self.maxEntries {
            recentSelections.removeLast(recentSelections.count - Self.maxEntries)
        }
        return recentSelections != originalRecent || backStack != originalBack || forwardStack != originalForward
    }
}
