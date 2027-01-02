// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Revisions that restart visible directory-size tasks after invalidation.

import FileModelKit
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
    private var activeCalculations: [ObjectIdentifier: UUID] = [:]

    // MARK: - Calculation Tokens
    func beginCalculation(for file: CustomFile) -> UUID {
        let token = UUID()
        activeCalculations[ObjectIdentifier(file)] = token
        return token
    }

    // MARK: - Finish Calculation
    @discardableResult
    func endCalculation(for file: CustomFile, token: UUID) -> Bool {
        let key = ObjectIdentifier(file)
        guard activeCalculations[key] == token else { return false }
        activeCalculations.removeValue(forKey: key)
        return true
    }

    // MARK: - Calculation Visibility
    func isCalculating(for file: CustomFile) -> Bool {
        activeCalculations[ObjectIdentifier(file)] != nil
    }

    // MARK: - Read Revision
    func value(for path: String) -> Int {
        values[Self.key(path)] ?? 0
    }

    // MARK: - Invalidate Revisions
    func bump(for paths: Set<String>) {
        for path in paths {
            let key = Self.key(path)
            values[key, default: 0] &+= 1
        }
    }

    // MARK: - Prune Revisions
    func prune(keeping roots: [URL]) {
        let normalizedRoots = roots.map { Self.key($0.path) }
        values = values.filter { path, _ in
            normalizedRoots.contains { path == $0 || path.hasPrefix($0 + "/") }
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
