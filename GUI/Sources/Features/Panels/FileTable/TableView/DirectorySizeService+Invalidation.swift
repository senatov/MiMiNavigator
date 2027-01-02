// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Marks directory-size caches stale without clearing visible values.

import Foundation

// MARK: - Directory Size Cache Invalidation
extension DirectorySizeService {
    func invalidateCache(affectedBy urls: [URL], throttle: Bool = true) async {
        let changedPaths = Set(urls.map { resolveURLForSizing($0).path }.filter { !$0.isEmpty })
        guard !changedPaths.isEmpty else { return }
        let isRelated: (String) -> Bool = { cachedPath in
            changedPaths.contains { changedPath in
                cachedPath == changedPath
                    || cachedPath.hasPrefix(changedPath + "/")
                    || changedPath.hasPrefix(cachedPath + "/")
            }
        }
        let affectedKeys = Set(memoryCache.keys)
            .union(validatedPaths)
            .union(lastRefreshAttempt.keys)
            .union(inFlightTasks.keys)
            .union(permanentlyUnavailable)
            .union(changedPaths)
        let relatedKeys = affectedKeys.filter(isRelated)
        validatedPaths = Set(validatedPaths.filter { !isRelated($0) })
        permanentlyUnavailable = Set(permanentlyUnavailable.filter { !isRelated($0) })
        budgetExceededPaths = Set(budgetExceededPaths.filter { !isRelated($0) })
        let inFlightKeys = inFlightTasks.keys.filter(isRelated)
        for path in inFlightKeys {
            if throttle {
                // Event-driven invalidation lets the running scan finish and
                // downgrades its result to approximate, so frequent events
                // cannot starve size determination.
                invalidatedInFlight.insert(path)
            } else {
                inFlightTasks[path]?.cancel()
                inFlightCancellation[path]?.cancel()
                inFlightTasks[path] = nil
                inFlightCancellation[path] = nil
                invalidatedInFlight.remove(path)
            }
        }
        // Event-driven invalidation never sets lastRefreshAttempt: a directory
        // without a known size must be measured immediately instead of showing
        // a dash until the idle throttle expires. Explicit refreshes (throttle
        // false) clear attempts so the next request rescans right away.
        if !throttle {
            for key in relatedKeys {
                lastRefreshAttempt.removeValue(forKey: key)
            }
        }
        if !relatedKeys.isEmpty || !inFlightKeys.isEmpty {
            log.debug("[DirectorySizeService] marked \(relatedKeys.count) entries stale and tracked \(inFlightKeys.count) scans; throttle=\(throttle)")
        }
    }
}
