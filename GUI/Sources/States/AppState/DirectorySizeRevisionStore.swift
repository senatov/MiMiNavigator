// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Revisions that restart visible directory-size tasks after invalidation.

import Foundation

// MARK: - Directory Size Revision Store
@MainActor
@Observable
final class DirectorySizeRevisionStore {
    private nonisolated static let firmlinkRoots = [
        "/private/tmp": "/tmp",
        "/private/var": "/var",
        "/private/etc": "/etc",
    ]
    private var values: [String: Int] = [:]
    @ObservationIgnored private var pendingRefreshes: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var pendingRefreshDates: [String: Date] = [:]

    // MARK: - Schedule Refresh
    func scheduleBump(
        for paths: Set<String>,
        after interval: TimeInterval = DirectorySizeService.refreshThrottleInterval
    ) {
        for path in paths {
            let key = Self.key(path)
            let delay = max(0, interval)
            if delay == 0 {
                bump(for: [key])
                continue
            }
            let fireDate = Date().addingTimeInterval(delay)
            if let existing = pendingRefreshDates[key], existing <= fireDate { continue }
            pendingRefreshes[key]?.cancel()
            let task = Task { [weak self] in
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled, let self else { return }
                self.pendingRefreshes.removeValue(forKey: key)
                self.pendingRefreshDates.removeValue(forKey: key)
                self.bump(for: [key])
            }
            pendingRefreshes[key] = task
            pendingRefreshDates[key] = fireDate
        }
    }

    // MARK: - Invalidate Revisions
    func bump(for paths: Set<String>) {
        for path in paths {
            let key = Self.key(path)
            cancelPendingRefresh(for: key)
            values[key, default: 0] &+= 1
        }
    }

    // MARK: - Pending Refresh Cleanup
    private func cancelPendingRefresh(for key: String) {
        pendingRefreshes.removeValue(forKey: key)?.cancel()
        pendingRefreshDates.removeValue(forKey: key)
    }

    // MARK: - Read Revision
    func value(for path: String) -> Int {
        values[Self.key(path)] ?? 0
    }

    // MARK: - Prune Revisions
    func prune(keeping roots: [URL]) {
        let normalizedRoots = roots.map { Self.key($0.path) }
        values = values.filter { path, _ in
            normalizedRoots.contains { path == $0 || path.hasPrefix($0 + "/") }
        }
        for key in Array(pendingRefreshes.keys) {
            let retained = normalizedRoots.contains { key == $0 || key.hasPrefix($0 + "/") }
            if !retained { cancelPendingRefresh(for: key) }
        }
    }

    // MARK: - Cheap Path Key
    /// Lexical firmlink normalization only; never resolve volume symlinks on MainActor.
    nonisolated static func key(_ path: String) -> String {
        let standardized = URL(fileURLWithPath: path).standardizedFileURL.path
        for (privateRoot, publicRoot) in firmlinkRoots
        where standardized == privateRoot || standardized.hasPrefix(privateRoot + "/") {
            return publicRoot + String(standardized.dropFirst(privateRoot.count))
        }
        return standardized
    }

    // MARK: - Original Panel Path
    nonisolated static func originalPath(for eventPath: String, watchedPath: String, streamPath: String) -> String {
        guard !streamPath.isEmpty, streamPath != watchedPath else { return eventPath }
        if eventPath == streamPath { return watchedPath }
        let resolvedPrefix = streamPath.hasSuffix("/") ? streamPath : streamPath + "/"
        let originalPrefix = watchedPath.hasSuffix("/") ? watchedPath : watchedPath + "/"
        guard eventPath.hasPrefix(resolvedPrefix) else { return eventPath }
        return originalPrefix + String(eventPath.dropFirst(resolvedPrefix.count))
    }
}
