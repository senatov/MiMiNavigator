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
    var path: String { HistoryPathPolicy.pathString(for: url) }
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
    private let historyFileURL: URL
    private static let defaultHistoryFileURL: URL = {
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
    private static func ensureHistoryDirectoryExists(at fileURL: URL) {
        let directoryURL = fileURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        } catch {
            log.error("[SelectionsHistory] failed to create history directory: \(error.localizedDescription)")
        }
    }

    private static func makeFileURL(from path: String) -> URL {
        HistoryPathPolicy.url(from: path)
    }

    private static func isAvailableDirectory(_ url: URL) -> Bool {
        HistoryPathPolicy.canOpen(url)
    }

    private static func shouldRetainDirectory(_ url: URL) -> Bool {
        HistoryPathPolicy.shouldRetain(url)
    }

    private static func historyKey(for url: URL) -> String {
        if HistoryPathPolicy.isRemote(url) { return url.absoluteString }
        let path = url.standardizedFileURL.path
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }
    // MARK: - Init
    init(historyFileURL: URL? = nil) {
        self.historyFileURL = historyFileURL ?? Self.defaultHistoryFileURL
        Self.ensureHistoryDirectoryExists(at: self.historyFileURL)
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
        guard Self.isAvailableDirectory(normalized) else {
            if !HistoryPathPolicy.isStaleMount(normalized) { remove(url: normalized) }
            return
        }
        if recordHistory && current?.standardizedFileURL == normalized { return }
        if recordHistory {
            if !HistoryPathPolicy.isRemote(normalized) {
                guard normalized.hasDirectoryPath else { return }
            }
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
        _ = pruneUnavailableDirectories()
        guard let index = backStack.lastIndex(where: { Self.isAvailableDirectory($0) }) else {
            updateNavigationState()
            return nil
        }
        let previous = backStack.remove(at: index)
        if let current, Self.isAvailableDirectory(current) { forwardStack.append(current) }
        current = previous
        updateNavigationState()
        saveToDisk()
        return previous
    }
    // MARK: - Forward
    func goForward() -> URL? {
        _ = pruneUnavailableDirectories()
        guard let index = forwardStack.lastIndex(where: { Self.isAvailableDirectory($0) }) else {
            updateNavigationState()
            return nil
        }
        let next = forwardStack.remove(at: index)
        if let current, Self.isAvailableDirectory(current) { backStack.append(current) }
        current = next
        updateNavigationState()
        saveToDisk()
        return next
    }
    // MARK: - History lists for UI
    func getBackHistory(limit: Int = 10) -> [URL] {
        _ = pruneUnavailableDirectories()
        return Array(backStack.filter { Self.isAvailableDirectory($0) }.suffix(limit).reversed())
    }
    func getForwardHistory(limit: Int = 10) -> [URL] {
        _ = pruneUnavailableDirectories()
        return Array(forwardStack.filter { Self.isAvailableDirectory($0) }.suffix(limit))
    }
    // MARK: - Recent selections (all entries, no limit)
    func getRecentSelections() -> [URL] {
        getRecentSelectionItems().map(\.url)
    }
    // MARK: - Recent selection items
    func getRecentSelectionItems() -> [RecentHistorySelection] {
        _ = pruneUnavailableDirectories()
        return recentSelections.filter { Self.isAvailableDirectory($0.url) }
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
        _ = pruneUnavailableDirectories()
    }
    // MARK: - Remove entry
    func remove(_ item: RecentHistorySelection) {
        remove(url: item.url)
    }

    func remove(url: URL) {
        let key = Self.historyKey(for: url)
        recentSelections.removeAll { Self.historyKey(for: $0.url) == key }
        backStack.removeAll { Self.historyKey(for: $0) == key }
        forwardStack.removeAll { Self.historyKey(for: $0) == key }
        if current.map(Self.historyKey(for:)) == key { current = nil }
        updateNavigationState()
        saveToDisk()
    }

    @discardableResult
    private func pruneUnavailableDirectories() -> Bool {
        let changed = sanitizePersistedHistory()
        if changed {
            updateNavigationState()
            saveToDisk()
        }
        return changed
    }
    // MARK: - Trim
    private func trimHistory() {
        if backStack.count > Self.maxEntries {
            backStack.removeFirst(backStack.count - Self.maxEntries)
        }
    }
    // MARK: - Update Navigation State
    private func updateNavigationState() {
        canGoBack = backStack.contains { Self.isAvailableDirectory($0) }
        canGoForward = forwardStack.contains { Self.isAvailableDirectory($0) }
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
        Self.ensureHistoryDirectoryExists(at: historyFileURL)
        let dto = HistoryDTO(
            backStack: backStack.map { HistoryPathPolicy.pathString(for: $0) },
            forwardStack: forwardStack.map { HistoryPathPolicy.pathString(for: $0) },
            current: current.map { HistoryPathPolicy.pathString(for: $0) },
            recentSelections: recentSelections.map { HistoryPathPolicy.pathString(for: $0.url) },
            recentSelectionEntries: recentSelections.map { item in
                RecentSelectionDTO(path: HistoryPathPolicy.pathString(for: item.url), addedAt: item.addedAt,
                                   snapshot: item.snapshot)
            }
        )
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(dto)
            try data.write(to: historyFileURL, options: .atomic)
        } catch {
            log.error("[SelectionsHistory] save failed: \(error.localizedDescription)")
        }
    }
    // MARK: - Load from JSON
    private func loadFromDisk() {
        Self.ensureHistoryDirectoryExists(at: historyFileURL)

        let fileURL = historyFileURL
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
        let originalCurrent = current
        backStack = backStack.filter(Self.shouldRetainDirectory)
        forwardStack = forwardStack.filter(Self.shouldRetainDirectory)
        if let current, !Self.shouldRetainDirectory(current) { self.current = nil }
        var seen = Set<String>()
        recentSelections = recentSelections
            .filter { Self.shouldRetainDirectory($0.url) }
            .sorted { $0.addedAt > $1.addedAt }
            .filter { item in
                seen.insert(Self.historyKey(for: item.url)).inserted
            }
        if recentSelections.count > Self.maxEntries {
            recentSelections.removeLast(recentSelections.count - Self.maxEntries)
        }
        return recentSelections != originalRecent || backStack != originalBack || forwardStack != originalForward || current != originalCurrent
    }
}
