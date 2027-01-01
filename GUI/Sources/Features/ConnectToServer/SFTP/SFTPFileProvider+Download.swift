//
//  SFTPFileProvider+Download.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 29.03.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//


import Citadel
import FileModelKit
import Foundation

extension SFTPFileProvider {

    // MARK: - Download

    @concurrent
    func downloadFile(remotePath: String) async throws -> URL {
        guard let url = try await prepareForOpening(remotePath: remotePath) else {
            throw RemoteProviderError.downloadFailed("Directory download requires recursive=true")
        }
        return url
    }

    // MARK: - Resolve links only for opening, never during recursive traversal
    /// Returns nil for a directory so the panel can navigate using the original link path.
    @concurrent
    func prepareForOpening(remotePath: String) async throws -> URL? {
        let normalizedRemotePath = normalizedDownloadRemotePath(remotePath)
        let sftp = try requireSFTPClient()
        let mode = try? await sftp.getAttributes(at: normalizedRemotePath).permissions
        try Task.checkCancellation()
        switch (mode ?? 0) & 0o170000 {
        case 0o040000: return nil
        case 0o100000: break
        default:
            // Some servers omit type bits or do not implement STAT.
            if (try? await listDirectory(normalizedRemotePath)) != nil { return nil }
            try Task.checkCancellation()
        }
        let temporaryURL = try makeTemporaryDownloadURL(for: normalizedRemotePath)
        do {
            try await downloadRegularFile(at: normalizedRemotePath, to: temporaryURL, using: sftp)
        } catch {
            try? FileManager.default.removeItem(at: temporaryURL.deletingLastPathComponent())
            throw error
        }
        let downloadedSize = localFileSize(at: temporaryURL)
        log.info("[SFTP] downloaded '\(normalizedRemotePath)' → '\(temporaryURL.path)' size=\(downloadedSize)")
        return temporaryURL
    }

    @concurrent
    func downloadToLocal(remotePath: String, localPath: String, recursive: Bool) async throws {
        let normalizedRemotePath = normalizedDownloadRemotePath(remotePath)
        let localURL = URL(fileURLWithPath: localPath)
        let sftp = try requireSFTPClient()

        if let entries = try? await listDirectory(normalizedRemotePath) {
            guard recursive else {
                throw RemoteProviderError.downloadFailed("Directory download requires recursive=true")
            }

            try await downloadDirectory(
                entries: entries,
                to: localURL,
                using: sftp,
                semaphore: TransferSemaphore(permits: SFTPTransferConcurrency.maxConcurrentFileTransfers)
            )
            return
        }

        try await downloadRegularFile(at: normalizedRemotePath, to: localURL, using: sftp)
    }

    // MARK: - Download helpers

    private func normalizedDownloadRemotePath(_ path: String) -> String {
        guard !path.isEmpty else { return remoteRootPath }
        return path.hasPrefix("/") ? path : "/\(path)"
    }

    // MARK: - Download Listed Directory
    /// Children transfer concurrently, bounded globally by the shared semaphore
    /// (permits are held only during file bodies, never during recursion).
    /// In-flight tasks per group are capped so huge directories do not
    /// allocate one task per entry.
    private func downloadDirectory(entries: [RemoteFileItem], to localURL: URL, using sftp: SFTPClient, semaphore: TransferSemaphore) async throws {
        try FileManager.default.createDirectory(at: localURL, withIntermediateDirectories: true)
        let maxInFlight = SFTPTransferConcurrency.maxConcurrentFileTransfers * 4
        try await withThrowingTaskGroup(of: Void.self) { group in
            var running = 0
            for entry in entries {
                try Task.checkCancellation()
                if running >= maxInFlight {
                    try await group.next()
                    running -= 1
                }
                group.addTask {
                    let childURL = localURL.appendingPathComponent(entry.name)
                    if entry.isDirectory {
                        let children = try await self.listDirectory(entry.path)
                        try await self.downloadDirectory(entries: children, to: childURL, using: sftp, semaphore: semaphore)
                    } else {
                        await semaphore.acquire()
                        defer { semaphore.release() }
                        try Task.checkCancellation()
                        try await self.downloadRegularFile(at: entry.path, to: childURL, using: sftp)
                    }
                }
                running += 1
            }
            try await group.waitForAll()
        }
    }

    // MARK: - Bounded File Download
    private func downloadRegularFile(at remotePath: String, to localURL: URL, using sftp: SFTPClient) async throws {
        try ensureParentDirectoryExists(for: localURL)
        let temporaryURL = localURL.deletingLastPathComponent().appendingPathComponent(".mimi-download-\(UUID().uuidString)")
        FileManager.default.createFile(atPath: temporaryURL.path, contents: nil)
        let output = try FileHandle(forWritingTo: temporaryURL)
        let handle = try await sftp.openFile(filePath: remotePath, flags: .read)
        do {
            let size = try await handle.readAttributes().size
            var offset: UInt64 = 0
            // Leave room for packet headers within the SSH channel's 32 KiB packet size.
            let chunkSize: UInt64 = 32_000
            while size.map({ offset < $0 }) ?? true {
                try Task.checkCancellation()
                let length = UInt32(size.map { min(chunkSize, $0 - offset) } ?? chunkSize)
                var buffer = try await handle.read(from: offset, length: length)
                guard let bytes = buffer.readBytes(length: buffer.readableBytes), !bytes.isEmpty else {
                    if size != nil { throw RemoteProviderError.downloadFailed("Unexpected end of remote file: \(remotePath)") }
                    break
                }
                try output.write(contentsOf: bytes)
                offset += UInt64(bytes.count)
            }
            try await handle.close()
            try output.close()
            try Task.checkCancellation()
            if FileManager.default.fileExists(atPath: localURL.path) {
                _ = try FileManager.default.replaceItemAt(localURL, withItemAt: temporaryURL)
            } else {
                try FileManager.default.moveItem(at: temporaryURL, to: localURL)
            }
            log.info("[SFTP] saved file '\(remotePath)' → '\(localURL.path)' bytes=\(offset)")
        } catch {
            try? await handle.close()
            try? output.close()
            try? FileManager.default.removeItem(at: temporaryURL)
            throw error
        }
    }

    private func makeTemporaryDownloadURL(for remotePath: String) throws -> URL {
        let fileName = (remotePath as NSString).lastPathComponent
        let temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("MiMiSFTP", isDirectory: true)

        try FileManager.default.createDirectory(
            at: temporaryDirectory,
            withIntermediateDirectories: true
        )

        let downloadDirectory = temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: downloadDirectory, withIntermediateDirectories: true)
        return downloadDirectory.appendingPathComponent(fileName)
    }

    private func localFileSize(at url: URL) -> Int64 {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
    }

    private func ensureParentDirectoryExists(for url: URL) throws {
        let parent = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: parent,
            withIntermediateDirectories: true
        )
    }

}
