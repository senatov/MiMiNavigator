// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Event-aware refresh cadence for recursive directory sizes.
//              Frequent FSEvents refresh sizes every activeRefreshInterval;
//              isolated changes keep the idle refreshThrottleInterval.

import Foundation

// MARK: - Directory Size Active Refresh
extension DirectorySizeService {
    // MARK: - Event Activity
    /// FSEvent activity for one path: last event time and the burst horizon.
    struct EventActivity {
        var lastEventAt: TimeInterval
        var activeUntil: TimeInterval
    }

    // MARK: - Note Event Activity
    /// Records event-driven invalidation for visible rows. A second event
    /// within the active interval opens a burst window during which sizes
    /// refresh every activeRefreshInterval instead of the idle throttle.
    func noteEventActivity(for paths: Set<String>) {
        let now = Date().timeIntervalSince1970
        for path in paths {
            let key = resolveURLForSizing(URL(fileURLWithPath: path)).path
            var activity = eventActivity[key] ?? EventActivity(lastEventAt: 0, activeUntil: 0)
            if now - activity.lastEventAt < Self.activeRefreshInterval {
                activity.activeUntil = now + Self.activeRefreshInterval
            }
            activity.lastEventAt = now
            eventActivity[key] = activity
        }
    }

    // MARK: - Effective Refresh Interval
    func effectiveRefreshInterval(forPath path: String, now: TimeInterval) -> TimeInterval {
        guard let activity = eventActivity[path], now < activity.activeUntil else {
            return Self.refreshThrottleInterval
        }
        return Self.activeRefreshInterval
    }

    // MARK: - Refresh Schedule Interval
    /// Revision-bump delay for invalidated rows: fast while events keep
    /// arriving for any of the paths, idle throttle otherwise.
    func refreshScheduleInterval(for paths: Set<String>) -> TimeInterval {
        let now = Date().timeIntervalSince1970
        for path in paths {
            let key = resolveURLForSizing(URL(fileURLWithPath: path)).path
            if effectiveRefreshInterval(forPath: key, now: now) == Self.activeRefreshInterval {
                return Self.activeRefreshInterval
            }
        }
        return Self.refreshThrottleInterval
    }

    // MARK: - Scan Completion
    /// Stores a completed scan. When events invalidated the path while the
    /// scan was running, the result is downgraded to approximate so frequent
    /// events cannot starve size determination; the running scan is never
    /// cancelled by event-driven invalidation.
    func finishScan(
        for url: URL,
        result: DirectorySizeScanResult,
        cancellation: DirectorySizeCancellationState
    ) async -> DirectorySizeScanResult {
        let key = resolveURLForSizing(url).path
        let wasInvalidated = invalidatedInFlight.remove(key) != nil
        guard !cancellation.isCancelled, !result.isCancelled else { return result }
        await storeCache(size: result.size, for: url, cancellation: cancellation)
        guard wasInvalidated, case let .exact(size) = result else { return result }
        validatedPaths.remove(key)
        log.debug("[DirectorySizeService] scan invalidated mid-flight, serving approximate size path='\(key)' size=\(size)")
        return .approximate(size)
    }
}
