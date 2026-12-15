import Darwin
import Foundation

// MARK: - Startup access
nonisolated struct StartupAccess: Sendable, Equatable {
    let diskDenied: Bool
    let foldersDenied: Bool

    // MARK: - Check effective directory access without reading file contents
    static func check(home: URL, tabs: [URL], probe: (URL) -> Int32 = directoryError) -> Self {
        // Protected directories are a proxy for Full Disk Access. Either may be absent.
        let diskDenied = ["Library/Safari", "Library/Mail"].contains {
            denied(probe(home.appendingPathComponent($0)))
        }
        let cloud = home.appendingPathComponent("Library/CloudStorage", isDirectory: true)
        var folders = [home.appendingPathComponent("Music"), home.appendingPathComponent("OneDrive")]
        var foldersDenied = false
        do {
            let providers = try FileManager.default.contentsOfDirectory(at: cloud, includingPropertiesForKeys: [])
            folders += providers.filter { $0.lastPathComponent.lowercased().hasPrefix("onedrive") }
        } catch {
            if (error as? CocoaError)?.code == .fileReadNoPermission {
                foldersDenied = true
            }
        }
        let prefix = home.path + "/"
        folders += tabs.filter {
            $0.isFileURL && $0.standardizedFileURL.path.hasPrefix(prefix) && !AppState.isRemotePath($0)
        }
        var seen = Set<String>()
        for folder in folders where seen.insert(folder.path).inserted {
            if denied(probe(folder)) { foldersDenied = true }
        }
        return Self(diskDenied: diskDenied, foldersDenied: foldersDenied)
    }

    // MARK: - Distinguish access denials from absent and offline folders
    private static func denied(_ code: Int32) -> Bool {
        code == EPERM || code == EACCES
    }

    // MARK: - Probe a single directory
    static func directoryError(_ url: URL) -> Int32 {
        guard let directory = opendir(url.path) else { return errno }
        defer { closedir(directory) }
        errno = 0
        if readdir(directory) == nil { return errno }
        return 0
    }
}
