// RemoteFileProvider.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Protocol for remote file access (SFTP, FTP, SMB, AFP).
//   Implementations: SFTPFileProvider, FTPFileProvider, NoOpRemoteFileProvider.

import FileModelKit
import Foundation


// MARK: - Remote Disk Space

/// Free/total bytes on the remote filesystem, when the protocol can report them.
struct RemoteDiskSpace: Sendable {
    let freeBytes: Int64
    let totalBytes: Int64?
}

// MARK: - RemoteFileProvider

protocol RemoteFileProvider: AnyObject, Sendable {
    var isConnected: Bool { get }
    var mountPath: String { get }
    @concurrent func connect(host: String, port: Int, user: String, password: String, remotePath: String) async throws
    @concurrent func listDirectory(_ path: String) async throws -> [RemoteFileItem]
    @concurrent func searchEntries(_ path: String) async throws -> [RemoteSearchEntry]
    /// Downloads a remote file to a local temp URL. Returns the local URL.
    @concurrent func downloadFile(remotePath: String) async throws -> URL
    /// Downloads file or directory to a specific local path. `recursive` enables dir tree copy.
    @concurrent func downloadToLocal(remotePath: String, localPath: String, recursive: Bool) async throws
    @concurrent func uploadToRemote(localPath: String, remotePath: String, recursive: Bool) async throws
    @concurrent func createFile(at remotePath: String) async throws
    @concurrent func createDirectory(at remotePath: String) async throws
    @concurrent func deleteItem(at remotePath: String, recursive: Bool) async throws
    @concurrent func disconnect() async
    /// Free disk space on the remote filesystem. Nil when the protocol cannot report it.
    @concurrent func fetchDiskSpace() async -> RemoteDiskSpace?
}

// MARK: - Search Listing Default
extension RemoteFileProvider {
    @concurrent func searchEntries(_ path: String) async throws -> [RemoteSearchEntry] {
        try await listDirectory(path).map { RemoteSearchEntry(item: $0, accessed: nil) }
    }

    // MARK: - Disk Space Default

    /// Protocols without a standard free-space query (FTP, WebDAV, S3) report nil.
    @concurrent func fetchDiskSpace() async -> RemoteDiskSpace? {
        nil
    }
}
