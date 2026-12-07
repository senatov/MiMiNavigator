import AppKit

// MARK: - Reversible photo metadata change
@MainActor
struct PhotoMetadataChange {
    let url: URL
    private let restore: () throws -> Void

    // MARK: - Set both filesystem dates and capture their original values
    static func applyFileDates(_ date: Date, to url: URL) throws -> Self? {
        let manager = FileManager.default
        let attributes = try manager.attributesOfItem(atPath: url.path)
        guard let created = attributes[.creationDate] as? Date,
              let modified = attributes[.modificationDate] as? Date else { throw ChangeError.attributesUnavailable }
        guard created != date || modified != date else { return nil }
        let identity = try FileIdentity(attributes)
        try manager.setAttributes([.creationDate: date, .modificationDate: date], ofItemAtPath: url.path)
        return Self(url: url) {
            let current = try manager.attributesOfItem(atPath: url.path)
            guard try FileIdentity(current) == identity,
                  current[.creationDate] as? Date == date,
                  current[.modificationDate] as? Date == date else { throw ChangeError.changed }
            try manager.setAttributes([.creationDate: created, .modificationDate: modified], ofItemAtPath: url.path)
        }
    }

    // MARK: - Append a Finder comment and capture its original text
    static func appendComment(_ line: String, to url: URL) throws -> Self? {
        let manager = FileManager.default
        let identity = try FileIdentity(manager.attributesOfItem(atPath: url.path))
        let result = try finderComment(at: url, command: """
            set newLine to \(line.appleScriptQuoted)
            if paragraphs of oldComment contains newLine then return {}
            set newComment to newLine
            if oldComment is not "" then set newComment to oldComment & linefeed & newLine
            set comment of photo to newComment
            return {oldComment, newComment}
            """)
        if result.numberOfItems == 0 { return nil }
        guard let original = result.atIndex(1)?.stringValue,
              let applied = result.atIndex(2)?.stringValue else { throw ChangeError.attributesUnavailable }
        return Self(url: url) {
            guard try FileIdentity(manager.attributesOfItem(atPath: url.path)) == identity else { throw ChangeError.changed }
            let result = try finderComment(at: url, command: """
                considering case, diacriticals, hyphens, punctuation and white space
                    if oldComment is not \(applied.appleScriptQuoted) then return false
                end considering
                set comment of photo to \(original.appleScriptQuoted)
                return true
                """)
            guard result.booleanValue else { throw ChangeError.changed }
        }
    }

    // MARK: - Run a Finder comment update
    private static func finderComment(at url: URL, command: String) throws -> NSAppleEventDescriptor {
        let script = """
        set photo to (POSIX file \(url.path.appleScriptQuoted)) as alias
        tell application id "com.apple.finder"
            set oldComment to comment of photo
            if oldComment is missing value then set oldComment to ""
            \(command)
        end tell
        """
        var error: NSDictionary?
        guard let result = NSAppleScript(source: script)?.executeAndReturnError(&error), error == nil else {
            throw ChangeError.finder(error?[NSAppleScript.errorMessage] as? String ?? "Finder comment is unavailable")
        }
        return result
    }

    // MARK: - Restore each changed field and report conflicts by file
    static func undo(_ changes: [Self], refresh: @escaping @MainActor () async -> Void) -> FileOperationOutcomePresenter.UndoOperation? {
        guard !changes.isEmpty else { return nil }
        return .init(isAvailable: { !PhotoMetadataUpdate.shared.isRunning }) {
            var restored: [String] = []
            var failures: [String] = []
            for change in changes.reversed() {
                do {
                    try change.restore()
                    restored.append(change.url.lastPathComponent)
                } catch {
                    failures.append("\(change.url.lastPathComponent) — \(error.localizedDescription)")
                }
            }
            let names = Array(Set(restored)).sorted().joined(separator: "\n")
            if !restored.isEmpty {
                InAppNoticeCenter.shared.showToast("Restored photo metadata", message: names)
                Task { await refresh() }
            }
            if !failures.isEmpty {
                InAppNoticeCenter.shared.showError(title: "Photo Metadata Undo Incomplete", message: failures.joined(separator: "\n"))
            }
        }
    }

    // MARK: - Identify the original file at its recorded path
    private struct FileIdentity: Equatable {
        let volume: NSNumber
        let inode: NSNumber

        init(_ attributes: [FileAttributeKey: Any]) throws {
            guard attributes[.type] as? FileAttributeType == .typeRegular,
                  let volume = attributes[.systemNumber] as? NSNumber,
                  let inode = attributes[.systemFileNumber] as? NSNumber else { throw ChangeError.attributesUnavailable }
            self.volume = volume
            self.inode = inode
        }
    }

    // MARK: - Change error
    private enum ChangeError: LocalizedError {
        case attributesUnavailable
        case changed
        case finder(String)

        var errorDescription: String? {
            switch self {
            case .attributesUnavailable: "File attributes are unavailable."
            case .changed: "The file or its metadata changed after the update."
            case .finder(let message): message
            }
        }
    }
}
