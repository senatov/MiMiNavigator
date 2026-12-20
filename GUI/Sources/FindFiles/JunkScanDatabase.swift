// JunkScanDatabase.swift
// MiMiNavigator
// Copyright © 2026 Senatov. All rights reserved.

import Foundation
import FindFilesKit
import SQLite3

// MARK: - Cleanup SQLite Cache
actor JunkScanDatabase {
    static let shared = JunkScanDatabase()
    var database: OpaquePointer?
    private var lastPrune = Date.distantPast
    let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    // MARK: - Open Database
    init(databaseURL: URL? = nil) {
        let inMemory = databaseURL == nil && ProcessInfo.isNavigatorTestHost
        let started = DispatchTime.now().uptimeNanoseconds
        var handle: OpaquePointer?
        do {
            let path: String
            if inMemory {
                path = ":memory:"
            } else {
                let url = try databaseURL ?? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                    .appendingPathComponent("MiMiNavigator/Cleanup.sqlite")
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                path = url.path
            }
            let result = sqlite3_open(path, &handle)
            try Self.check(result, database: handle, operation: "open")
            try Self.check(sqlite3_busy_timeout(handle, 750), database: handle, operation: "set busy timeout")
            try Self.check(sqlite3_exec(handle, "PRAGMA journal_mode=WAL", nil, nil, nil), database: handle, operation: "enable WAL")
            try Self.check(sqlite3_exec(handle, Self.schema, nil, nil, nil), database: handle, operation: "initialize schema")
            database = handle
            let elapsed = (DispatchTime.now().uptimeNanoseconds - started) / 1_000_000
            log.info("[Cleanup] database ready storage=\(inMemory ? "memory" : "file") elapsedMs=\(elapsed) pid=\(getpid())")
        } catch {
            if let handle { sqlite3_close_v2(handle) }
            log.error("[Cleanup] SQLite cache unavailable: \(error.localizedDescription)")
        }
    }

    isolated deinit {
        if let database { sqlite3_close_v2(database) }
    }

    private static let schema = """
        BEGIN IMMEDIATE;
        CREATE TABLE IF NOT EXISTS hashes (path TEXT PRIMARY KEY, size INTEGER NOT NULL, modified REAL NOT NULL, digest TEXT NOT NULL, seen REAL NOT NULL);
        CREATE INDEX IF NOT EXISTS hashes_seen ON hashes(seen);
        CREATE TABLE IF NOT EXISTS snapshots (root TEXT PRIMARY KEY, payload BLOB NOT NULL, saved REAL NOT NULL);
        CREATE TABLE IF NOT EXISTS local_ai_reviews (path TEXT NOT NULL, provider TEXT NOT NULL, modified REAL NOT NULL, recommend INTEGER NOT NULL, PRIMARY KEY(path, provider));
        CREATE TABLE IF NOT EXISTS scan_state (root TEXT PRIMARY KEY, active INTEGER NOT NULL, visited INTEGER NOT NULL);
        CREATE TABLE IF NOT EXISTS scan_queue (root TEXT NOT NULL, path TEXT NOT NULL, PRIMARY KEY(root, path));
        CREATE TABLE IF NOT EXISTS scan_files (root TEXT NOT NULL, path TEXT NOT NULL, size INTEGER NOT NULL, modified REAL NOT NULL, PRIMARY KEY(root, path));
        CREATE TABLE IF NOT EXISTS scan_directories (root TEXT NOT NULL, path TEXT NOT NULL, PRIMARY KEY(root, path));
        CREATE TABLE IF NOT EXISTS scan_candidates (root TEXT NOT NULL, path TEXT NOT NULL, payload BLOB NOT NULL, PRIMARY KEY(root, path));
        CREATE TABLE IF NOT EXISTS file_index (path TEXT PRIMARY KEY, root TEXT NOT NULL, size INTEGER NOT NULL, modified REAL NOT NULL);
        CREATE INDEX IF NOT EXISTS file_index_size ON file_index(size);
        CREATE TABLE IF NOT EXISTS global_candidates (id INTEGER PRIMARY KEY CHECK(id = 1), payload BLOB NOT NULL);
        COMMIT;
        """

    // MARK: - Cached Digest
    func digest(for url: URL, size: Int64, modified: Date) -> String? {
        guard let database else { return nil }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, "SELECT digest FROM hashes WHERE path = ? AND size = ? AND modified = ?", -1, &statement, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(statement) }
        bind(url.path, to: statement, at: 1)
        sqlite3_bind_int64(statement, 2, size)
        sqlite3_bind_double(statement, 3, modified.timeIntervalSince1970)
        guard sqlite3_step(statement) == SQLITE_ROW, let pointer = sqlite3_column_text(statement, 0) else { return nil }
        return String(cString: pointer)
    }

    // MARK: - Save Digest
    func saveDigest(_ digest: String, for url: URL, size: Int64, modified: Date) {
        writeCache("save digest") {
            try withStatement("INSERT OR REPLACE INTO hashes (path, size, modified, digest, seen) VALUES (?, ?, ?, ?, ?)", operation: "save digest") { statement in
                try check(bind(url.path, to: statement, at: 1), operation: "bind digest path")
                try check(sqlite3_bind_int64(statement, 2, size), operation: "bind digest size")
                try check(sqlite3_bind_double(statement, 3, modified.timeIntervalSince1970), operation: "bind digest modification time")
                try check(bind(digest, to: statement, at: 4), operation: "bind digest")
                try check(sqlite3_bind_double(statement, 5, Date().timeIntervalSince1970), operation: "bind digest access time")
                try check(sqlite3_step(statement), expected: SQLITE_DONE, operation: "save digest")
            }
        }
    }

    // MARK: - Cached AI Review
    func aiReview(for url: URL, modified: Date, provider: String) -> Bool? {
        guard let database else { return nil }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, "SELECT recommend FROM local_ai_reviews WHERE path = ? AND modified = ? AND provider = ?", -1, &statement, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(statement) }
        bind(url.path, to: statement, at: 1)
        sqlite3_bind_double(statement, 2, modified.timeIntervalSince1970)
        bind(provider, to: statement, at: 3)
        guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
        return sqlite3_column_int(statement, 0) == 1
    }

    // MARK: - Save AI Review
    func saveAIReview(_ recommend: Bool, for url: URL, modified: Date, provider: String) {
        writeCache("save AI review") {
            try withStatement("INSERT OR REPLACE INTO local_ai_reviews (path, modified, recommend, provider) VALUES (?, ?, ?, ?)", operation: "save AI review") { statement in
                try check(bind(url.path, to: statement, at: 1), operation: "bind review path")
                try check(sqlite3_bind_double(statement, 2, modified.timeIntervalSince1970), operation: "bind review modification time")
                try check(sqlite3_bind_int(statement, 3, recommend ? 1 : 0), operation: "bind recommendation")
                try check(bind(provider, to: statement, at: 4), operation: "bind review provider")
                try check(sqlite3_step(statement), expected: SQLITE_DONE, operation: "save AI review")
            }
        }
    }

    // MARK: - Save Cached Candidates
    func saveSnapshot(_ candidates: [JunkCandidate], root: URL) {
        writeCache("save snapshot") {
            try writeSnapshot(candidates, root: root)
        }
        pruneOldDigests()
    }

    // MARK: - Write Snapshot
    func writeSnapshot(_ candidates: [JunkCandidate], root: URL) throws {
        let payload = try JSONEncoder().encode(candidates)
        try withStatement("INSERT OR REPLACE INTO snapshots (root, payload, saved) VALUES (?, ?, ?)", operation: "save snapshot") { statement in
            try check(bind(root.path, to: statement, at: 1), operation: "bind snapshot root")
            try bindBlob(payload, to: statement, at: 2, operation: "snapshot")
            try check(sqlite3_bind_double(statement, 3, Date().timeIntervalSince1970), operation: "bind snapshot time")
            try check(sqlite3_step(statement), expected: SQLITE_DONE, operation: "save snapshot")
        }
    }

    // MARK: - Prune Old Digests
    func pruneOldDigests() {
        guard database != nil, Date().timeIntervalSince(lastPrune) > 86_400 else { return }
        writeCache("prune old digests") {
            _ = try maintainCache()
            lastPrune = .now
        }
    }

    // MARK: - Load Candidates
    func loadSnapshot(root: URL, access: JunkScanAccess = .full, excludedPaths: [String] = []) -> [JunkCandidate] {
        guard let database else { return [] }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, "SELECT payload FROM snapshots WHERE root = ?", -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        bind(root.path, to: statement, at: 1)
        guard sqlite3_step(statement) == SQLITE_ROW, let pointer = sqlite3_column_blob(statement, 0) else { return [] }
        let payload = Data(bytes: pointer, count: Int(sqlite3_column_bytes(statement, 0)))
        let decoded = (try? JSONDecoder().decode([JunkCandidate].self, from: payload)) ?? []
        return decoded.filter { candidate in
            let path = candidate.url.path
            guard !JunkScanScope.isUserExcluded(path, excludedPaths: excludedPaths),
                  JunkScanScope.mayInspect(path, from: root, access: access) else { return false }
            let leftover = candidate.kind == .appLeftover && FindFilesLeftoverSafety.searchDirectories.contains {
                path == $0.appendingPathComponent(candidate.url.lastPathComponent).path
            }
            let processFile = candidate.kind == .processArtifact && candidate.url.deletingLastPathComponent().standardizedFileURL ==
                FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs", isDirectory: true).standardizedFileURL
            let browserData = (candidate.kind == .browserCache || candidate.kind == .browserPrivacy)
                && JunkBrowserDataScanner.isRecognized(candidate)
            let appCache = candidate.kind == .appCache && JunkScanEngine.isApplicationCacheRoot(candidate.url, excludedPaths: excludedPaths)
            let developerCache = candidate.kind == .developerCache && JunkScanEngine.isDeveloperCacheRoot(candidate.url, excludedPaths: excludedPaths)
            let recognized = leftover || processFile || browserData || appCache || developerCache || (path.hasPrefix(root.path + "/") && !JunkScanEngine.shouldExclude(path))
            return recognized && FileManager.default.fileExists(atPath: path)
        }
    }

    // MARK: - Bind Text
    @discardableResult
    func bind(_ value: String, to statement: OpaquePointer?, at index: Int32) -> Int32 {
        value.withCString { sqlite3_bind_text(statement, index, $0, -1, transient) }
    }
}
