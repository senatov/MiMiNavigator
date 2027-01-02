// SearchHistoryManager.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 14.02.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Manages search history for Find Files combo boxes — persisted in UserDefaults

import Foundation

// MARK: - Search History Manager
/// Stores up to 32 recent values per field, no duplicates, newest first
@MainActor
final class SearchHistoryManager {

    static let shared = SearchHistoryManager()

    // MARK: - History Keys
    enum HistoryKey: String {
        case fileNamePattern = "findFiles.history.fileNamePattern"
        case searchDirectory = "findFiles.history.searchDirectory"
        case searchText = "findFiles.history.searchText"
    }

    private let maxItems = 32
    private let defaults: MiMiDefaults
    private let keyPrefix: String

    init(defaults: MiMiDefaults = .shared, keyPrefix: String = "") {
        self.defaults = defaults
        self.keyPrefix = keyPrefix
    }

    // MARK: - Storage

    private func storageKey(for key: HistoryKey) -> String {
        keyPrefix + key.rawValue
    }

    private func storedHistory(for key: HistoryKey) -> [String] {
        defaults.stringArray(forKey: storageKey(for: key)) ?? []
    }

    private func directoryURL(for value: String) -> URL {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return HistoryPathPolicy.url(from: (trimmed as NSString).expandingTildeInPath)
    }

    // MARK: - Public API

    /// Get history for a key (newest first)
    func history(for key: HistoryKey) -> [String] {
        guard key == .searchDirectory else { return storedHistory(for: key) }
        _ = pruneNonexistentDirectories()
        return storedHistory(for: key).filter { value in
            !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && HistoryPathPolicy.canOpen(directoryURL(for: value))
        }
    }

    @discardableResult
    func pruneNonexistentDirectories() -> Bool {
        let key = HistoryKey.searchDirectory
        let items = storedHistory(for: key)
        let retained = items.filter { value in
            !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && HistoryPathPolicy.shouldRetain(directoryURL(for: value))
        }
        guard retained != items else { return false }
        defaults.set(retained, forKey: storageKey(for: key))
        log.info("[SearchHistory] Pruned \(items.count - retained.count) unavailable search directories")
        return true
    }

    /// Add a value to history (moves to top if exists, no duplicates)
    func add(_ value: String, for key: HistoryKey) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if key == .searchDirectory { _ = pruneNonexistentDirectories() }
        var items = storedHistory(for: key)
        items.removeAll { $0 == trimmed }
        items.insert(trimmed, at: 0)
        if items.count > maxItems {
            items = Array(items.prefix(maxItems))
        }
        defaults.set(items, forKey: storageKey(for: key))
        log.debug("[SearchHistory] Added '\(trimmed)' to \(storageKey(for: key)), total: \(items.count)")
    }

    func remove(_ value: String, for key: HistoryKey) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let items = storedHistory(for: key)
        let retained = items.filter { $0.trimmingCharacters(in: .whitespacesAndNewlines) != trimmed }
        guard retained != items else { return }
        defaults.set(retained, forKey: storageKey(for: key))
        log.info("[SearchHistory] Removed '\(trimmed)' from \(storageKey(for: key))")
    }
}
