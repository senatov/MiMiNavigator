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
        let cancelledPaths = inFlightTasks.keys.filter(isRelated)
        for path in cancelledPaths {
            inFlightTasks[path]?.cancel()
            inFlightCancellation[path]?.cancel()
            inFlightTasks[path] = nil
            inFlightCancellation[path] = nil
        }
        let now = Date().timeIntervalSince1970
        for key in relatedKeys {
            if throttle {
                if lastRefreshAttempt[key] == nil { lastRefreshAttempt[key] = now }
            } else {
                lastRefreshAttempt.removeValue(forKey: key)
            }
        }
        if !relatedKeys.isEmpty || !cancelledPaths.isEmpty {
            log.debug("[DirectorySizeService] marked \(relatedKeys.count) entries stale and cancelled \(cancelledPaths.count) scans; throttle=\(throttle)")
        }
    }
}
