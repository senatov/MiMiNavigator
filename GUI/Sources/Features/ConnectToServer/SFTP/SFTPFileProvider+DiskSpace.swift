//
//  SFTPFileProvider+DiskSpace.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 30.12.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//
//  Description: Remote free disk space via the OpenSSH statvfs@openssh.com
//  SFTP extension (Citadel patch, see Vendor/Citadel/UPSTREAM.md).

import Citadel
import Foundation

extension SFTPFileProvider {

    // MARK: - Disk Space

    /// Query free/total bytes on the remote filesystem.
    /// Returns nil when the server does not implement statvfs@openssh.com.
    @concurrent
    func fetchDiskSpace() async -> RemoteDiskSpace? {
        do {
            let sftp = try requireSFTPClient()
            let path = remoteRootPath.isEmpty ? "/" : remoteRootPath
            let stats = try await sftp.statVFS(atPath: path)
            let free = Int64(clamping: stats.freeBytes)
            let total = Int64(clamping: stats.totalBytes)
            log.debug("[SFTP] statvfs path='\(path)' free=\(free) total=\(total) bsize=\(stats.blockSize) frsize=\(stats.fragmentSize)")
            return RemoteDiskSpace(freeBytes: free, totalBytes: total > 0 ? total : nil)
        } catch {
            log.debug("[SFTP] statvfs unavailable path='\(remoteRootPath)': \(error)")
            return nil
        }
    }
}
