//
//  AppState+OSMountedVolumes.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 28.05.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//  Description: Detection of volumes mounted by the OS (cloud providers, network volumes).
//

import Foundation

// MARK: - OS-Mounted Remote Volumes
extension AppState {

    // MARK: - OS-Mounted Remote Path
    /// True for files on volumes mounted by the OS instead of the app:
    /// cloud File Provider volumes (iCloud Drive, ~/Library/CloudStorage providers)
    /// and non-local network volumes mounted under /Volumes.
    nonisolated static func isOSMountedRemotePath(_ url: URL) -> Bool {
        guard url.isFileURL else { return false }
        if isAppManagedNetworkMountPath(url) { return false }
        let path = url.standardizedFileURL.path
        if path.contains("/Library/CloudStorage/") || path.contains("/Library/Mobile Documents/") { return true }
        guard path.hasPrefix("/Volumes/") else { return false }
        let values = try? url.resourceValues(forKeys: [.volumeIsLocalKey])
        return values?.volumeIsLocal == false
    }

    // MARK: - Immediate Delete Required
    /// True when the file must be deleted permanently without Trash:
    /// app-managed SMB mounts and OS-mounted remote volumes do not support recycling,
    /// and NSWorkspace.recycle shows a per-file system confirmation on them.
    nonisolated static func requiresImmediateDelete(_ url: URL) -> Bool {
        isAppManagedNetworkMountPath(url) || isOSMountedRemotePath(url)
    }
}
