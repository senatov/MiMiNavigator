import Foundation
import SQLite3

// MARK: - Checked SQLite Operations
extension JunkScanDatabase {
    // MARK: - Check Result
    static func check(_ result: Int32, expected: Int32 = SQLITE_OK, database: OpaquePointer?, operation: String) throws {
        guard result == expected else {
            let message = database.map { String(cString: sqlite3_errmsg($0)) } ?? String(cString: sqlite3_errstr(result))
            log.error("[Cleanup] SQLite \(operation) failed (\(result)): \(message)")
            throw JunkScanError.databaseFailure
        }
    }

    // MARK: - Check Statement Result
    func check(_ result: Int32, expected: Int32 = SQLITE_OK, operation: String) throws {
        try Self.check(result, expected: expected, database: database, operation: operation)
    }

    // MARK: - Prepare and Finalize
    func withStatement<T>(_ sql: String, operation: String, _ body: (OpaquePointer) throws -> T) throws -> T {
        guard let database else { throw JunkScanError.databaseFailure }
        var statement: OpaquePointer?
        try check(sqlite3_prepare_v2(database, sql, -1, &statement, nil), operation: "prepare \(operation)")
        guard let statement else { throw JunkScanError.databaseFailure }
        defer { sqlite3_finalize(statement) }
        return try body(statement)
    }

    // MARK: - Execute Write Transaction
    func transaction(_ operation: String, _ body: () throws -> Void) throws {
        guard let database else { throw JunkScanError.databaseFailure }
        try check(sqlite3_exec(database, "BEGIN IMMEDIATE", nil, nil, nil), operation: "begin \(operation)")
        do {
            try body()
            try check(sqlite3_exec(database, "COMMIT", nil, nil, nil), operation: "commit \(operation)")
        } catch {
            if sqlite3_get_autocommit(database) == 0 {
                do {
                    try check(sqlite3_exec(database, "ROLLBACK", nil, nil, nil), operation: "rollback \(operation)")
                } catch {
                    sqlite3_close_v2(database)
                    self.database = nil
                }
            }
            throw error
        }
    }

    // MARK: - Report Optional Cache Writes
    func writeCache(_ operation: String, _ write: () throws -> Void) {
        do {
            try write()
        } catch {
            log.warning("[Cleanup] Could not \(operation): \(error.localizedDescription)")
        }
    }

    // MARK: - Bind Blob
    func bindBlob(_ payload: Data, to statement: OpaquePointer, at index: Int32, operation: String) throws {
        guard let count = Int32(exactly: payload.count) else {
            try check(SQLITE_TOOBIG, operation: "bind \(operation)")
            return
        }
        let result = payload.withUnsafeBytes { bytes in
            sqlite3_bind_blob(statement, index, bytes.baseAddress, count, transient)
        }
        try check(result, operation: "bind \(operation)")
    }
}
