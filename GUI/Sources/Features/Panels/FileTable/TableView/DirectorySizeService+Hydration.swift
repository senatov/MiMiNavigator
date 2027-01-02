// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Batch hydration of stable directory sizes before sorting.

import FileModelKit
import Foundation

extension DirectorySizeService {
    // MARK: - Batch Cache Hydration
    func hydrateCachedSizes(for files: [CustomFile]) async -> Int {
        let candidates = files.filter {
            ($0.isDirectory || $0.isSymbolicDirectory)
                && !$0.isAppBundle
                && $0.cachedDirectorySize == nil
                && !Self.isExpensiveAutomaticRoot($0.urlValue)
                && !AppState.isAppManagedNetworkMountPath($0.urlValue)
        }
        guard !candidates.isEmpty else { return 0 }
        var items: [String: (file: CustomFile, url: URL)] = [:]
        for file in candidates {
            let url = resolveURLForSizing(file.urlValue)
            items[url.path] = (file, url)
        }
        var hydrated = 0
        var missing: [String] = []
        for (path, item) in items {
            guard let mtime = fileModificationTime(forResolvedPath: path, urlForScope: item.url) else { continue }
            if var entry = memoryCache[path], entry.size != Self.unavailableSize {
                entry.lastAccess = Date().timeIntervalSince1970
                memoryCache[path] = entry
                let isExact = validatedPaths.contains(path) && entry.mtime == mtime
                applyCachedSize(entry.size, isExact: isExact, to: item.file)
                hydrated += 1
            } else {
                missing.append(path)
            }
        }
        guard !missing.isEmpty,
              let persisted = try? await persistentCache?.entries(
                namespace: cacheNamespace, keys: missing, refreshingAccess: false
              )
        else { return hydrated }
        for path in missing {
            guard let item = items[path], let stored = persisted[path],
                  let entry = try? JSONDecoder().decode(CacheEntry.self, from: stored.payload),
                  entry.size != Self.unavailableSize,
                  let mtime = fileModificationTime(forResolvedPath: path, urlForScope: item.url),
                  entry.mtime == mtime
            else { continue }
            var accessed = entry
            accessed.lastAccess = Date().timeIntervalSince1970
            memoryCache[path] = accessed
            applyCachedSize(entry.size, isExact: false, to: item.file)
            hydrated += 1
        }
        if hydrated > 0 {
            log.debug("[DirectorySizeService] batch hydrated \(hydrated) stable directory sizes")
        }
        return hydrated
    }

    // MARK: - Apply Cached Size
    private func applyCachedSize(_ size: Int64, isExact: Bool, to file: CustomFile) {
        file.cachedDirectorySize = size
        file.cachedShallowSize = nil
        file.setDirectorySizeExact(isExact)
        file.sizeCalculationStarted = false
    }
}
