// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Batch hydration of session directory sizes before sorting.

import FileModelKit
import Foundation

extension DirectorySizeService {
    // MARK: - Batch Memory Hydration
    func hydrateCachedSizes(for files: [CustomFile]) async -> Int {
        let candidates = files.filter {
            ($0.isDirectory || $0.isSymbolicDirectory)
                && !$0.isAppBundle
                && $0.cachedDirectorySize == nil
                && !Self.isExpensiveAutomaticRoot($0.urlValue)
                && !AppState.isAppManagedNetworkMountPath($0.urlValue)
        }
        guard !candidates.isEmpty else { return 0 }
        var hydrated = 0
        for file in candidates {
            let url = resolveURLForSizing(file.urlValue)
            guard let mtime = fileModificationTime(forResolvedPath: url.path, urlForScope: url),
                  let entry = memoryCache[url.path],
                  entry.size != Self.unavailableSize,
                  entry.mtime == mtime
            else { continue }
            applyCachedSize(entry.size, to: file)
            hydrated += 1
        }
        if hydrated > 0 {
            log.debug("[DirectorySizeService] batch hydrated \(hydrated) memory directory sizes")
        }
        return hydrated
    }

    // MARK: - Apply Cached Size
    private func applyCachedSize(_ size: Int64, to file: CustomFile) {
        file.cachedDirectorySize = size
        file.cachedShallowSize = nil
        file.sizeIsExact = true
        file.sizeCalculationStarted = false
    }
}
