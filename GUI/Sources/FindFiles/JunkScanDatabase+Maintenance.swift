import Foundation
import SQLite3

// MARK: - Fixed Cleanup Cache Operations
extension JunkScanDatabase {
    // MARK: - Bounded Expiration and Passive WAL Checkpoint
    func maintainCache() throws -> Int {
        guard let database else { throw JunkScanError.databaseFailure }
        var deleted = 0
        try transaction("expire cache batch") {
            let sql = "DELETE FROM hashes WHERE rowid IN (SELECT rowid FROM hashes WHERE seen < strftime('%s','now') - 2592000 ORDER BY seen LIMIT 500)"
            try check(sqlite3_exec(database, sql, nil, nil, nil), operation: "expire digests")
            deleted = Int(sqlite3_changes(database))
        }
        let status = sqlite3_wal_checkpoint_v2(database, "main", SQLITE_CHECKPOINT_PASSIVE, nil, nil)
        if status != SQLITE_BUSY { try check(status, operation: "passive checkpoint") }
        return deleted
    }

    // MARK: - Read Aggregate Statistics
    func cacheMetrics() throws -> String {
        guard let database, let filename = sqlite3_db_filename(database, "main") else { throw JunkScanError.databaseFailure }
        let start = ProcessInfo.processInfo.systemUptime
        let path = String(cString: filename)
        let wal = (try? FileManager.default.attributesOfItem(atPath: path + "-wal")[.size] as? NSNumber)?.int64Value ?? 0
        let pages = try scalar("PRAGMA page_count")
        let bytes = try scalar("PRAGMA page_size")
        let free = try scalar("PRAGMA freelist_count")
        let stale = try scalar("SELECT count(*) FROM hashes WHERE seen < strftime('%s','now') - 2592000")
        let hashes = try scalar("SELECT count(*) FROM hashes")
        let reviews = try scalar("SELECT count(*) FROM local_ai_reviews")
        let index = try scalar("SELECT count(*) FROM file_index")
        let mainTables = pages * bytes > 128 * 1_048_576 ? "Table breakdown skipped above 128 MiB" : try withStatement("SELECT name, pgsize FROM dbstat WHERE aggregate = TRUE AND name IN ('file_index','hashes','local_ai_reviews','snapshots')", operation: "measure tables") { statement in
            var sizes = [String]()
            while true {
                let step = sqlite3_step(statement)
                if step == SQLITE_DONE { break }
                try check(step, expected: SQLITE_ROW, operation: "read table sizes")
                if let name = sqlite3_column_text(statement, 0) {
                    sizes.append("\(String(cString: name)) \(sqlite3_column_int64(statement, 1) / 1024) KiB")
                }
            }
            return sizes.joined(separator: " · ")
        }
        let elapsed = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
        return "Cleanup.sqlite · \(pages * bytes / 1024) KiB · reusable \(free * bytes / 1024) KiB · WAL \(wal / 1024) KiB\nIndexed files \(index) · AI reviews \(reviews) · digests \(hashes) · expired \(stale) · query time \(elapsed) ms\n\(mainTables)"
    }

    private func scalar(_ sql: String) throws -> Int64 {
        try withStatement(sql, operation: "measure cache") { statement in
            try check(sqlite3_step(statement), expected: SQLITE_ROW, operation: "measure cache")
            return sqlite3_column_int64(statement, 0)
        }
    }
}
