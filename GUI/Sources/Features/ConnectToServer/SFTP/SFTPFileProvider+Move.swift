// SFTPFileProvider+Move.swift
// MiMiNavigator
// Copyright © 2026 Senatov. All rights reserved.

import Citadel
import Foundation

// MARK: - SFTP Server-Side Move
extension SFTPFileProvider {
    @concurrent
    func moveItem(at sourcePath: String, to destinationPath: String) async throws {
        let sftp = try requireSFTPClient()
        try await sftp.rename(at: sourcePath, to: destinationPath)
        log.info("[SFTP] renamed '\(sourcePath)' → '\(destinationPath)'")
    }

    // MARK: - Rename Without Replacing the Destination
    @concurrent
    func renameItem(at sourcePath: String, to destinationPath: String) async throws {
        let parent = (destinationPath as NSString).deletingLastPathComponent
        guard try await !listDirectory(parent).contains(where: { $0.path == destinationPath }) else {
            throw CocoaError(.fileWriteFileExists, userInfo: [NSFilePathErrorKey: destinationPath])
        }
        try await moveItem(at: sourcePath, to: destinationPath)
    }
}
