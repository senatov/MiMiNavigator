// HistoryPathPolicy.swift
// MiMiNavigator
//
// Description: Shared availability rules for persisted directory history.

import Foundation

// MARK: - History Path Policy
enum HistoryPathPolicy {
    static func isRemote(_ url: URL) -> Bool {
        if AppState.isRemotePath(url) || PathUtils.isRemoteURL(url) { return true }
        guard let scheme = url.scheme?.lowercased(), scheme != "file" else { return false }
        return !url.isFileURL
    }

    static func url(from path: String) -> URL {
        if let url = URL(string: path), isRemote(url) { return url }
        return URL(fileURLWithPath: path)
    }

    static func pathString(for url: URL) -> String {
        isRemote(url) ? url.absoluteString : url.path
    }

    static func isExistingLocalDirectory(_ url: URL) -> Bool {
        guard url.isFileURL, !isRemote(url) else { return false }
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    static func isStaleMount(_ url: URL) -> Bool {
        AppState.isStaleAppManagedNetworkMountPath(url)
    }

    static func shouldRetain(_ url: URL) -> Bool {
        isRemote(url) || isStaleMount(url) || isExistingLocalDirectory(url)
    }

    static func canOpen(_ url: URL) -> Bool {
        isRemote(url) || (!isStaleMount(url) && isExistingLocalDirectory(url))
    }
}
