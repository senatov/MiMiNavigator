// JunkScanDatabase+Traversal.swift
// MiMiNavigator
// Copyright © 2026 Senatov. All rights reserved.

import Foundation
import SQLite3

// MARK: - Persisted Directory Traversal
extension JunkScanDatabase {
    // MARK: - Begin or Resume
    func beginTraversal(root: URL) throws -> Int {
        let visited: Int? = try withStatement("SELECT visited FROM scan_state WHERE root = ? AND active = 1", operation: "read scan state") { statement in
            try check(bind(root.path, to: statement, at: 1), operation: "bind scan root")
            let result = sqlite3_step(statement)
            if result == SQLITE_ROW { return Int(sqlite3_column_int64(statement, 0)) }
            try check(result, expected: SQLITE_DONE, operation: "read scan state")
            return nil
        }
        if let visited { return visited }
        try transaction("start traversal") {
            for table in ["scan_queue", "scan_files", "scan_directories", "scan_candidates", "scan_state"] {
                try execute("DELETE FROM \(table) WHERE root = ?", root.path, operation: "clear \(table)")
            }
            try execute("INSERT INTO scan_queue(root, path) VALUES (?, ?)", root.path, root.path, operation: "enqueue scan root")
            try execute("INSERT INTO scan_state(root, active, visited) VALUES (?, 1, 0)", root.path, operation: "create scan state")
        }
        return 0
    }

    // MARK: - Next Pending Directory
    func nextDirectory(root: URL) throws -> URL? {
        try withStatement("SELECT path FROM scan_queue WHERE root = ? ORDER BY path LIMIT 1", operation: "read scan queue") { statement in
            try check(bind(root.path, to: statement, at: 1), operation: "bind scan root")
            let result = sqlite3_step(statement)
            if result == SQLITE_ROW, let pointer = sqlite3_column_text(statement, 0) {
                return URL(fileURLWithPath: String(cString: pointer), isDirectory: true)
            }
            try check(result, expected: SQLITE_DONE, operation: "read scan queue")
            return nil
        }
    }

    // MARK: - Commit One Directory
    func saveDirectory(_ batch: JunkDirectoryBatch, root: URL) throws {
        try transaction("save directory") {
            try saveFiles(batch.files, root: root)
            try insertPaths(batch.childDirectories, root: root, table: "scan_queue")
            try insertPaths(batch.childDirectories, root: root, table: "scan_directories")
            try saveCandidates(batch.candidates, root: root)
            try execute("DELETE FROM scan_queue WHERE root = ? AND path = ?", root.path, batch.directory.path, operation: "dequeue directory")
            try execute("UPDATE scan_state SET visited = visited + \(batch.visited) WHERE root = ?", root.path, operation: "update visited count")
        }
    }

    // MARK: - Save Scanned Files
    private func saveFiles(_ files: [JunkFileRecord], root: URL) throws {
        try withStatement("INSERT OR REPLACE INTO scan_files(root, path, size, modified) VALUES (?, ?, ?, ?)", operation: "save scanned files") { statement in
            for file in files {
                try check(bind(root.path, to: statement, at: 1), operation: "bind scan root")
                try check(bind(file.url.path, to: statement, at: 2), operation: "bind scanned path")
                try check(sqlite3_bind_int64(statement, 3, file.size), operation: "bind scanned size")
                try check(sqlite3_bind_double(statement, 4, file.modified.timeIntervalSince1970), operation: "bind scanned modification time")
                try check(sqlite3_step(statement), expected: SQLITE_DONE, operation: "save scanned file")
                try check(sqlite3_reset(statement), operation: "reset scanned file statement")
            }
        }
    }

    // MARK: - Save Scan Candidates
    private func saveCandidates(_ candidates: [JunkCandidate], root: URL) throws {
        let encoder = JSONEncoder()
        try withStatement("INSERT OR REPLACE INTO scan_candidates(root, path, payload) VALUES (?, ?, ?)", operation: "save scan candidates") { statement in
            for candidate in candidates {
                try check(bind(root.path, to: statement, at: 1), operation: "bind scan root")
                try check(bind(candidate.id, to: statement, at: 2), operation: "bind candidate path")
                try bindBlob(encoder.encode(candidate), to: statement, at: 3, operation: "scan candidate")
                try check(sqlite3_step(statement), expected: SQLITE_DONE, operation: "save scan candidate")
                try check(sqlite3_reset(statement), operation: "reset scan candidate statement")
            }
        }
    }

    // MARK: - Read Persisted Records
    func traversalData(root: URL) throws -> (files: [JunkFileRecord], directories: [URL], candidates: [JunkCandidate]) {
        let files = try readRows("SELECT path, size, modified FROM scan_files WHERE root = ?", root: root, operation: "read scanned files") { statement in
            guard let path = sqlite3_column_text(statement, 0) else { throw JunkScanError.databaseFailure }
            let url = URL(fileURLWithPath: String(cString: path))
            let modified = Date(timeIntervalSince1970: sqlite3_column_double(statement, 2))
            return JunkFileRecord(url: url, size: sqlite3_column_int64(statement, 1), modified: modified)
        }
        let directories = try readRows("SELECT path FROM scan_directories WHERE root = ?", root: root, operation: "read scanned directories") { statement in
            guard let path = sqlite3_column_text(statement, 0) else { throw JunkScanError.databaseFailure }
            return URL(fileURLWithPath: String(cString: path), isDirectory: true)
        }
        return (files, directories, try traversalCandidates(root: root))
    }

    // MARK: - Read Partial Candidates
    func traversalCandidates(root: URL) throws -> [JunkCandidate] {
        let decoder = JSONDecoder()
        return try readRows("SELECT payload FROM scan_candidates WHERE root = ?", root: root, operation: "read scan candidates") { statement in
            guard let pointer = sqlite3_column_blob(statement, 0) else { throw JunkScanError.databaseFailure }
            let data = Data(bytes: pointer, count: Int(sqlite3_column_bytes(statement, 0)))
            return try decoder.decode(JunkCandidate.self, from: data)
        }
    }

    // MARK: - Publish Completed Traversal
    func finishTraversal(root: URL, candidates: [JunkCandidate]) throws {
        try transaction("finish traversal") {
            try writeSnapshot(candidates, root: root)
            try execute("UPDATE scan_state SET active = 0 WHERE root = ?", root.path, operation: "mark scan complete")
            try execute("DELETE FROM file_index WHERE root = ?", root.path, operation: "remove old file index")
            try execute("INSERT INTO file_index(path, root, size, modified) SELECT path, root, size, modified FROM scan_files WHERE root = ?", root.path, operation: "publish file index")
            for table in ["scan_queue", "scan_files", "scan_directories", "scan_candidates"] {
                try execute("DELETE FROM \(table) WHERE root = ?", root.path, operation: "clear \(table)")
            }
        }
        pruneOldDigests()
    }

    // MARK: - Insert Path Rows
    private func insertPaths(_ paths: [URL], root: URL, table: String) throws {
        try withStatement("INSERT OR IGNORE INTO \(table)(root, path) VALUES (?, ?)", operation: "insert \(table)") { statement in
            for path in paths {
                try check(bind(root.path, to: statement, at: 1), operation: "bind scan root")
                try check(bind(path.path, to: statement, at: 2), operation: "bind directory path")
                try check(sqlite3_step(statement), expected: SQLITE_DONE, operation: "insert \(table)")
                try check(sqlite3_reset(statement), operation: "reset \(table) statement")
            }
        }
    }

    // MARK: - Execute Bound SQL
    private func execute(_ sql: String, _ values: String..., operation: String) throws {
        try withStatement(sql, operation: operation) { statement in
            for (index, value) in values.enumerated() {
                try check(bind(value, to: statement, at: Int32(index + 1)), operation: "bind \(operation)")
            }
            try check(sqlite3_step(statement), expected: SQLITE_DONE, operation: operation)
        }
    }

    // MARK: - Read All Bound Rows
    private func readRows<T>(_ sql: String, root: URL, operation: String, transform: (OpaquePointer) throws -> T) throws -> [T] {
        try withStatement(sql, operation: operation) { statement in
            try check(bind(root.path, to: statement, at: 1), operation: "bind scan root")
            var rows: [T] = []
            var result = sqlite3_step(statement)
            while result == SQLITE_ROW {
                rows.append(try transform(statement))
                result = sqlite3_step(statement)
            }
            try check(result, expected: SQLITE_DONE, operation: operation)
            return rows
        }
    }
}
