// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Persistent directory-size entries and session validation rules.

import CacheKit
import Foundation

// MARK: - Cache Entry Codable
extension DirectorySizeService.CacheEntry: Codable {
    enum CodingKeys: String, CodingKey {
        case size, mtime, calculatedAt, lastAccess
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        size = try container.decode(Int64.self, forKey: .size)
        mtime = try container.decode(TimeInterval.self, forKey: .mtime)
        calculatedAt = try container.decodeIfPresent(TimeInterval.self, forKey: .calculatedAt) ?? 0
        lastAccess = try container.decodeIfPresent(TimeInterval.self, forKey: .lastAccess)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(size, forKey: .size)
        try container.encode(mtime, forKey: .mtime)
        try container.encode(calculatedAt, forKey: .calculatedAt)
        try container.encodeIfPresent(lastAccess, forKey: .lastAccess)
    }
}

// MARK: - Directory Size Persistence
extension DirectorySizeService {
    // MARK: - Validated Memory Lookup
    func validatedMemorySize(for url: URL) async -> Int64? {
        let resolvedURL = resolveURLForSizing(url)
        let path = resolvedURL.path
        guard validatedPaths.contains(path), var entry = memoryCache[path],
              entry.size != Self.unavailableSize
        else { return nil }
        guard let mtime = fileModificationTime(forResolvedPath: path, urlForScope: resolvedURL),
              entry.mtime == mtime
        else {
            validatedPaths.remove(path)
            return nil
        }
        entry.lastAccess = Date().timeIntervalSince1970
        memoryCache[path] = entry
        return entry.size
    }

    // MARK: - Stale Cache Lookup
    func cacheEntry(for url: URL) async -> CacheEntry? {
        let resolvedURL = resolveURLForSizing(url)
        let path = resolvedURL.path
        if var entry = memoryCache[path], entry.size != Self.unavailableSize {
            entry.lastAccess = Date().timeIntervalSince1970
            memoryCache[path] = entry
            return entry
        }
        guard let mtime = fileModificationTime(forResolvedPath: path, urlForScope: resolvedURL),
              let persisted = try? await persistentCache?.entry(namespace: cacheNamespace, key: path),
              let entry = try? JSONDecoder().decode(CacheEntry.self, from: persisted.payload),
              entry.size != Self.unavailableSize,
              entry.mtime == mtime
        else { return nil }
        var accessed = entry
        accessed.lastAccess = Date().timeIntervalSince1970
        memoryCache[path] = accessed
        return accessed
    }

    // MARK: - Cache Store
    func storeCache(size: Int64, for url: URL, cancellation: DirectorySizeCancellationState) async {
        guard size != Self.unavailableSize, !cancellation.isCancelled else { return }
        let resolvedURL = resolveURLForSizing(url)
        let path = resolvedURL.path
        guard let mtime = fileModificationTime(forResolvedPath: path, urlForScope: resolvedURL) else { return }
        let now = Date().timeIntervalSince1970
        let entry = CacheEntry(size: size, mtime: mtime, calculatedAt: now, lastAccess: now)
        memoryCache[path] = entry
        validatedPaths.insert(path)
        trimMemoryCacheIfNeeded()
        if let payload = try? JSONEncoder().encode(entry) {
            try? await persistentCache?.set(
                namespace: cacheNamespace,
                key: path,
                payload: payload,
                expiresAt: Date().addingTimeInterval(persistentLifetime)
            )
        }
    }

    // MARK: - Memory Trimming
    private func trimMemoryCacheIfNeeded() {
        guard memoryCache.count > cacheEntryLimit else { return }
        let overflow = memoryCache.count - cacheEntryLimit
        let oldestKeys = memoryCache.sorted {
            ($0.value.lastAccess ?? $0.value.mtime) < ($1.value.lastAccess ?? $1.value.mtime)
        }.prefix(overflow).map(\.key)
        for key in oldestKeys {
            memoryCache[key] = nil
            validatedPaths.remove(key)
            lastRefreshAttempt.removeValue(forKey: key)
        }
    }

    // MARK: - Persistent Pruning
    func prunePersistentCache(keeping roots: [String]) async {
        let policy = CachePruningPolicy(
            retainedKeyPrefixes: roots,
            maximumIdleAge: persistentLifetime,
            maximumEntryCount: 4_096,
            maximumTotalCost: 16 * 1_024 * 1_024
        )
        if let removed = try? await persistentCache?.prune(namespace: cacheNamespace, policy: policy), removed > 0 {
            log.info("[DirectorySizeService] pruned \(removed) persistent entries")
        }
    }

    // MARK: - Removed Paths
    func removePersistentCache(affectedBy urls: [URL]) async {
        for url in urls {
            let path = resolveURLForSizing(url).path
            memoryCache.removeValue(forKey: path)
            validatedPaths.remove(path)
            lastRefreshAttempt.removeValue(forKey: path)
            eventActivity.removeValue(forKey: path)
            try? await persistentCache?.remove(namespace: cacheNamespace, key: path)
        }
    }

    // MARK: - Volume Mount Purge
    func purgePersistentVolumesCache() async {
        try? await persistentCache?.remove(namespace: cacheNamespace, keyPrefix: "/Volumes/")
    }
}
