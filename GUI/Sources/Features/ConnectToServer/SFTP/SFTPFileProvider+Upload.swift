//
//  SFTPFileProvider+Upload.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 29.03.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//

import Citadel
import FileModelKit
import Foundation
import NIOCore

extension SFTPFileProvider {

    typealias UploadProgress = @MainActor @Sendable (_ path: String, _ fraction: Double, _ created: Bool?) throws -> Void

    // MARK: - Upload / mkdir / delete

    @concurrent
    func uploadToRemote(localPath: String, remotePath: String, recursive: Bool) async throws {
        try await uploadToRemote(localPath: localPath, remotePath: remotePath, recursive: recursive, progress: nil)
    }

    // MARK: - Upload with Progress
    @concurrent
    func uploadToRemote(localPath: String, remotePath: String, recursive: Bool, progress: UploadProgress?) async throws {
        let localURL = URL(fileURLWithPath: localPath)
        let normalizedRemotePath = normalizeUploadRemotePath(remotePath)

        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: localURL.path, isDirectory: &isDirectory) else {
            throw RemoteProviderError.downloadFailed("Local path not found: \(localURL.path)")
        }

        if isDirectory.boolValue {
            guard recursive else {
                throw RemoteProviderError.downloadFailed("Directory upload requires recursive=true")
            }

            log.info("[SFTP] recursive upload '\(localURL.path)' → '\(normalizedRemotePath)'")
            try await uploadDirectory(
                from: localURL,
                to: normalizedRemotePath,
                progress: progress,
                semaphore: TransferSemaphore(permits: SFTPTransferConcurrency.maxConcurrentFileTransfers)
            )
            return
        }

        log.info("[SFTP] upload '\(localURL.path)' → '\(normalizedRemotePath)'")
        try await uploadRegularFile(from: localURL, to: normalizedRemotePath, progress: progress)
    }

    @concurrent
    func createFile(at remotePath: String) async throws {
        let sftp = try requireSFTPClient()
        let normalizedRemotePath = normalizeUploadRemotePath(remotePath)
        try await ensureRemoteParentDirectoryExists(for: normalizedRemotePath)
        let handle = try await sftp.openFile(
            filePath: normalizedRemotePath,
            flags: [.write, .create, .forceCreate]
        )
        do {
            try await handle.close()
            log.info("[SFTP] created empty file '\(normalizedRemotePath)'")
        } catch {
            try? await handle.close()
            throw error
        }
    }

    @concurrent
    func createDirectory(at remotePath: String) async throws {
        _ = try await ensureUploadDirectory(at: remotePath)
    }

    // MARK: - Ensure Upload Directory
    private func ensureUploadDirectory(at remotePath: String) async throws -> Bool {
        let sftp = try requireSFTPClient()
        let normalizedRemotePath = normalizeUploadRemotePath(remotePath)
        if isDirectoryEnsured(normalizedRemotePath) { return false }

        do {
            try await sftp.createDirectory(atPath: normalizedRemotePath)
            markDirectoryEnsured(normalizedRemotePath)
            log.info("[SFTP] mkdir '\(normalizedRemotePath)'")
            return true
        } catch {
            let message = error.localizedDescription.lowercased()
            if message.contains("file exists") {
                markDirectoryEnsured(normalizedRemotePath)
                log.debug("[SFTP] mkdir ignored for '\(normalizedRemotePath)': \(error.localizedDescription)")
                return false
            }
            if (try? await sftp.listDirectory(atPath: normalizedRemotePath)) != nil {
                markDirectoryEnsured(normalizedRemotePath)
                log.debug("[SFTP] mkdir target already exists '\(normalizedRemotePath)'")
                return false
            }
            throw error
        }
    }

    // MARK: - Delete Remote Item
    @concurrent
    func deleteItem(at remotePath: String, recursive: Bool) async throws {
        let path = remotePath.hasPrefix("/") ? remotePath : "/\(remotePath)"
        let parent = (path as NSString).deletingLastPathComponent
        guard path != "/", let entry = try await listDirectory(parent).first(where: { $0.path == path }) else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: path])
        }
        try await deleteRemoteEntry(entry, recursive: recursive)
    }

    // MARK: - Delete Listed Entry
    private func deleteRemoteEntry(_ entry: RemoteFileItem, recursive: Bool) async throws {
        let sftp = try requireSFTPClient()
        if entry.isDirectory {
            if recursive {
                for child in try await listDirectory(entry.path) {
                    try await deleteRemoteEntry(child, recursive: true)
                }
            }
            try await sftp.rmdir(at: entry.path)
        } else {
            try await sftp.remove(at: entry.path)
        }
        log.info("[SFTP] deleted '\(entry.path)'")
    }

    // MARK: - Upload helpers

    private func normalizeUploadRemotePath(_ path: String) -> String {
        guard !path.isEmpty else { return remoteRootPath }
        return path.hasPrefix("/") ? path : "/\(path)"
    }

    private func appendUploadRemoteComponent(_ name: String, to remotePath: String) -> String {
        let base = normalizeUploadRemotePath(remotePath)
        return base == "/" ? "/\(name)" : base + "/\(name)"
    }

    private func uploadRegularFile(from localURL: URL, to remotePath: String, progress: UploadProgress?) async throws {
        try await progress?(remotePath, 0, nil)
        let sftp = try requireSFTPClient()
        let normalizedRemotePath = normalizeUploadRemotePath(remotePath)
        try await ensureRemoteParentDirectoryExists(for: normalizedRemotePath)
        let temporaryPath = normalizedRemotePath + ".mimi-upload-\(UUID().uuidString)"
        let backupPath = normalizedRemotePath + ".mimi-backup-\(UUID().uuidString)"
        let source = try FileHandle(forReadingFrom: localURL)
        let expectedSize = try source.seekToEnd()
        try source.seek(toOffset: 0)
        let handle = try await sftp.openFile(filePath: temporaryPath, flags: [.write, .create])
        var staged = true
        var backedUp = false
        do {
            var offset: UInt64 = 0
            while true {
                try Task.checkCancellation()
                guard let chunk = try source.read(upToCount: 256 * 1024), !chunk.isEmpty else { break }
                var buffer = ByteBufferAllocator().buffer(capacity: chunk.count)
                buffer.writeBytes(chunk)
                try await handle.write(buffer, at: offset)
                offset += UInt64(chunk.count)
                try await progress?(remotePath, min(0.99, Double(offset) / Double(max(1, expectedSize))), nil)
            }
            try await handle.close()
            try source.close()
            guard offset == expectedSize else {
                throw RemoteProviderError.downloadFailed("Local file changed during upload: \(localURL.path)")
            }
            let stagedHandle = try await sftp.openFile(filePath: temporaryPath, flags: .read)
            let stagedSize = try await stagedHandle.readAttributes().size
            try await stagedHandle.close()
            guard stagedSize == expectedSize else {
                throw RemoteProviderError.downloadFailed("Remote upload size mismatch: \(normalizedRemotePath)")
            }
            let parent = (normalizedRemotePath as NSString).deletingLastPathComponent
            let name = (normalizedRemotePath as NSString).lastPathComponent
            let entries = try await listDirectory(parent.isEmpty ? "/" : parent)
            if let existing = entries.first(where: { $0.name == name }) {
                guard !existing.isDirectory else {
                    throw CocoaError(.fileWriteFileExists, userInfo: [NSFilePathErrorKey: normalizedRemotePath])
                }
                try await sftp.rename(at: normalizedRemotePath, to: backupPath)
                backedUp = true
            }
            try Task.checkCancellation()
            try await sftp.rename(at: temporaryPath, to: normalizedRemotePath)
            staged = false
            if backedUp { try? await sftp.remove(at: backupPath) }
            log.info("[SFTP] published \(offset) bytes to '\(normalizedRemotePath)'")
        } catch {
            try? await handle.close()
            try? source.close()
            if backedUp { try? await sftp.rename(at: backupPath, to: normalizedRemotePath) }
            if staged { try? await sftp.remove(at: temporaryPath) }
            throw error
        }
        try await progress?(remotePath, 1, !backedUp)
    }

    // MARK: - Upload Directory
    /// Children upload concurrently, bounded globally by the shared semaphore
    /// (permits held only during file bodies). Progress fractions derive from a
    /// locked completed-counter, not from completion order.
    private func uploadDirectory(from localURL: URL, to remotePath: String, progress: UploadProgress?, semaphore: TransferSemaphore) async throws {
        try await progress?(remotePath, 0, nil)
        let normalizedRemotePath = normalizeUploadRemotePath(remotePath)
        let created = try await ensureUploadDirectory(at: normalizedRemotePath)

        let childURLs = try FileManager.default.contentsOfDirectory(
            at: localURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: []
        )
        let counter = UploadProgressCounter(total: childURLs.count)
        let maxInFlight = SFTPTransferConcurrency.maxConcurrentFileTransfers * 4
        try await withThrowingTaskGroup(of: Void.self) { group in
            var running = 0
            for childURL in childURLs {
                try Task.checkCancellation()
                if running >= maxInFlight {
                    try await group.next()
                    running -= 1
                }
                group.addTask {
                    let childName = childURL.lastPathComponent
                    let childRemotePath = self.appendUploadRemoteComponent(childName, to: normalizedRemotePath)
                    let values = try childURL.resourceValues(forKeys: [.isDirectoryKey])
                    let childProgress = self.mappedProgress(progress, counter: counter)
                    if values.isDirectory == true {
                        try await self.uploadDirectory(from: childURL, to: childRemotePath, progress: childProgress, semaphore: semaphore)
                        counter.markCompleted()
                    } else {
                        await semaphore.acquire()
                        defer { semaphore.release() }
                        try Task.checkCancellation()
                        try await self.uploadRegularFile(from: childURL, to: childRemotePath, progress: childProgress)
                        counter.markCompleted()
                    }
                }
                running += 1
            }
            try await group.waitForAll()
        }
        try await progress?(remotePath, 1, created)
    }

    // MARK: - Mapped Progress

    /// Wraps the parent progress closure so fractions reflect the shared
    /// completed-counter instead of completion order. Kept as a separate
    /// method — nested closure literals crash the Swift 6.4 type checker.
    private func mappedProgress(_ progress: UploadProgress?, counter: UploadProgressCounter) -> UploadProgress? {
        guard let progress else { return nil }
        return { path, fraction, createdFlag in
            try progress(path, counter.fraction(adding: fraction), createdFlag)
        }
    }

    private func ensureRemoteParentDirectoryExists(for remotePath: String) async throws {
        let normalizedRemotePath = normalizeUploadRemotePath(remotePath)
        let parentPath = (normalizedRemotePath as NSString).deletingLastPathComponent
        let normalizedParent = parentPath.isEmpty ? "/" : parentPath

        guard normalizedParent != "/" else { return }

        var currentPath = ""
        for component in normalizedParent.split(separator: "/") {
            currentPath += "/\(component)"
            if isDirectoryEnsured(currentPath) { continue }
            try await createDirectory(at: currentPath)
        }
    }

}
