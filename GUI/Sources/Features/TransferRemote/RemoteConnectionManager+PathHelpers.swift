//
//  RemoteConnectionManager+PathHelpers.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 04.05.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//

import Foundation
import NetworkKit

// MARK: - Remote Path Helpers
extension RemoteConnectionManager {

    // MARK: - URL-bound Connection Lookup
    func connection(for remoteURL: URL) -> RemoteConnection? {
        guard let scheme = remoteURL.scheme?.lowercased(), let host = remoteURL.host?.lowercased() else { return nil }
        let matches = connections.filter {
            $0.server.remoteProtocol.urlScheme == scheme
                && $0.server.host.lowercased() == host
                && $0.server.remoteURLUser == (remoteURL.user(percentEncoded: false) ?? "")
                && $0.server.port == (remoteURL.port ?? $0.server.remoteProtocol.defaultPort)
        }
        guard scheme == RemoteProtocol.webdav.urlScheme || scheme == RemoteProtocol.s3.urlScheme else { return matches.first }
        let path = remoteURL.path.split(separator: "/")
        return matches.filter { path.starts(with: $0.server.remotePath.split(separator: "/")) }
            .max { $0.server.remotePath.split(separator: "/").count < $1.server.remotePath.split(separator: "/").count }
    }

    func requireConnection(for remoteURL: URL) throws -> RemoteConnection {
        guard let connection = connection(for: remoteURL) else { throw RemoteProviderError.notConnected }
        return connection
    }

    func parentPath(for path: String) -> String {
        let parent = (path as NSString).deletingLastPathComponent
        return parent.isEmpty ? "/" : parent
    }

    static func normalizeHost(_ host: String) -> String {
        host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func normalizeRemotePath(_ path: String) -> String {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "/" }
        return trimmed
    }
}

// MARK: - SMB Mount Helpers
extension RemoteConnectionManager {

    func expectedSMBMountPointPaths(for server: RemoteServer) -> [String] {
        guard let decodedShare = Self.firstSMBShareComponent(in: server.remotePath) else { return [] }
        guard !decodedShare.isEmpty else { return [] }
        let systemPath = URL(fileURLWithPath: "/Volumes", isDirectory: true)
            .appendingPathComponent(decodedShare, isDirectory: true)
            .path
        let managedPath = SMBMountPath.mountPointURL(
            host: server.host,
            user: server.user,
            shareName: decodedShare
        ).path
        return [managedPath, systemPath]
    }

    static func firstSMBShareComponent(in remotePath: String) -> String? {
        let trimmed = normalizeRemotePath(remotePath)
        let components = trimmed.split(separator: "/", omittingEmptySubsequences: true)
        guard let share = components.first else { return nil }
        let decodedShare = String(share).removingPercentEncoding ?? String(share)
        return decodedShare.isEmpty ? nil : decodedShare
    }

    static func isSMBMounted(atPath path: String) -> Bool {
        guard FileManager.default.fileExists(atPath: path) else { return false }
        let mountURL = URL(fileURLWithPath: path, isDirectory: true)
        let keys: Set<URLResourceKey> = [.volumeIsLocalKey, .volumeLocalizedFormatDescriptionKey]
        guard let mountedVolumes = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: Array(keys),
            options: []
        ) else {
            return false
        }
        for volumeURL in mountedVolumes where volumeURL.path == mountURL.path {
            guard let values = try? volumeURL.resourceValues(forKeys: keys) else { continue }
            guard values.volumeIsLocal == false else { continue }
            let description = values.volumeLocalizedFormatDescription?.lowercased() ?? ""
            if description.contains("smb") {
                return true
            }
        }
        return false
    }
}
