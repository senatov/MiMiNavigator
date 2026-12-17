import AppKit
import FindFilesKit

// MARK: - Read-Only Launch Service Evidence
enum ServiceAudit {
    static let roots = [
        FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/LaunchAgents"),
        URL(filePath: "/Library/LaunchAgents"), URL(filePath: "/Library/LaunchDaemons")
    ]

    static func protected(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path.lowercased()
        return roots.contains { path == $0.path.lowercased() || path.hasPrefix($0.path.lowercased() + "/") }
    }

    // MARK: - Installer Receipt Evidence
    static func receiptIDs() -> Set<String> {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: "/var/db/receipts")) ?? []
        return Set(names.filter { $0.hasSuffix(".plist") }.map { String($0.dropLast(6)).lowercased() })
    }

    static func hasReceipt(_ name: String, in receipts: Set<String>) -> Bool {
        var key = name.lowercased()
        while key.contains(".") {
            if receipts.contains(key) { return true }
            guard let dot = key.lastIndex(of: ".") else { break }
            key = String(key[..<dot])
        }
        return false
    }

    // MARK: - Inspect Only Explicit Local Program Paths
    static func missingProgram(_ data: Data) -> (label: String, program: String)? {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let label = plist["Label"] as? String, !label.isEmpty, !label.hasPrefix("com.apple."),
              plist["RootDirectory"] == nil, plist["BundleProgram"] == nil,
              let program = plist["Program"] as? String ?? (plist["ProgramArguments"] as? [String])?.first,
              program.hasPrefix("/"), !program.hasPrefix("/Volumes/"), !program.hasPrefix("/Network/"),
              !program.contains("/../"), !program.utf8.contains(0) else { return nil }
        var info = stat()
        guard lstat(program, &info) != 0, errno == ENOENT else { return nil }
        return (label.lowercased(), program)
    }

    // MARK: - Correlate Process Executables
    static func activePaths() -> Set<String> {
        var ids = [pid_t](repeating: 0, count: 8192)
        let count = ids.withUnsafeMutableBytes { proc_listallpids($0.baseAddress, Int32($0.count)) }
        var buffer = [UInt8](repeating: 0, count: 4096)
        var paths = Set<String>()
        for pid in ids.prefix(max(0, Int(count))) where pid > 0 {
            let size = proc_pidpath(pid, &buffer, UInt32(buffer.count))
            if size > 0 { paths.insert(String(decoding: buffer.prefix(Int(size)), as: UTF8.self)) }
        }
        return paths
    }

    // MARK: - Revalidate App Ownership at Trash Time
    @concurrent static func mayRemove(_ url: URL) async -> Bool {
        guard !protected(url), FindFilesLeftoverSafety.searchDirectories.contains(where: {
            $0.standardizedFileURL.path == url.deletingLastPathComponent().standardizedFileURL.path
        }), FindFilesLeftoverSafety.isCandidate(url, installedIdentities: FindFilesLeftoverSafety.installedApplicationIdentities())
        else { return false }
        let name = url.lastPathComponent.lowercased()
        guard !hasReceipt(name, in: receiptIDs()) else { return false }
        return await MainActor.run {
            !NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier).contains { name.contains($0.lowercased()) }
        }
    }

    // MARK: - Inspect Launch Items Without Executing Their Contents
    @concurrent static func report(excluded: [String]) async throws -> [String] {
        let files = FileManager.default
        let installed = FindFilesLeftoverSafety.installedApplicationIdentities()
        let active = activePaths()
        let receipts = receiptIDs()
        var rows = [String]()
        for root in roots where !JunkScanScope.isUserExcluded(root.path, excludedPaths: excluded) {
            guard (try? root.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false,
                  let entries = try? files.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { continue }
            for file in entries where file.pathExtension == "plist" {
                try Task.checkCancellation()
                guard !JunkScanScope.isUserExcluded(file.path, excludedPaths: excluded),
                      let meta = try? file.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey]),
                      meta.isSymbolicLink == false, meta.isRegularFile == true, (meta.fileSize ?? Int.max) <= 262144,
                      let data = try? Data(contentsOf: file), let item = missingProgram(data), !JunkScanScope.isUserExcluded(item.program, excludedPaths: excluded) else { continue }
                let owner = installed.contains { !$0.isEmpty && item.label.hasPrefix($0 + ".") || $0 == item.label }
                let receipt = receipts.contains { item.label == $0 || item.label.hasPrefix($0 + ".") || $0.hasPrefix(item.label + ".") }
                let evidence = [owner ? "possible installed owner" : nil, receipt ? "related receipt" : nil,
                                active.contains(item.program) ? "active executable" : nil].compactMap { $0 }
                let detail = evidence.isEmpty ? "ownership unknown" : evidence.joined(separator: ", ")
                rows.append("\(file.path)\nMissing executable: \(item.program) · \(detail)")
            }
        }
        return rows.sorted()
    }
}
