// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Stable stale values and event-aware throttled refresh policy.

import Foundation

// MARK: - Directory Size Refresh Policy
extension DirectorySizeService {
    // MARK: - Cached Request Result
    func cachedRequestResult(for url: URL) async -> DirectorySizeScanResult? {
        if let exact = await validatedMemorySize(for: url) {
            return .exact(exact)
        }
        let resolvedURL = resolveURLForSizing(url)
        let path = resolvedURL.path
        let now = Date().timeIntervalSince1970
        guard let attempt = lastRefreshAttempt[path] else { return nil }
        let elapsed = now - attempt
        guard elapsed < effectiveRefreshInterval(forPath: path, now: now) else { return nil }
        if let entry = await cacheEntry(for: resolvedURL) {
            return .stale(entry.size)
        }
        return .throttled
    }

    // MARK: - Refresh Delay
    func refreshDelay(for url: URL) async -> TimeInterval {
        let path = resolveURLForSizing(url).path
        let now = Date().timeIntervalSince1970
        guard let attempt = lastRefreshAttempt[path] else { return 0 }
        let elapsed = now - attempt
        return max(0, effectiveRefreshInterval(forPath: path, now: now) - elapsed)
    }
}
