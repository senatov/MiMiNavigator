// DragDropManager+RemoteTransfer.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Remote upload and safe staged download support for drag-and-drop.

import FileModelKit
import Foundation

// MARK: - Remote Transfers
extension DragDropManager {
    // MARK: - Remote Upload
    @discardableResult
    func performRemoteUpload(
        _ kind: FileTransferAction,
        operation: FileTransferOperation,
        appState: AppState
    ) async -> Bool {
        guard let operationLease = ProgressOperationGate.shared.acquire("remote-upload") else { return false }
        defer { ProgressOperationGate.shared.release(operationLease) }
        guard kind != .abort else { return false }
        guard let connection = RemoteConnectionManager.shared.connection(for: operation.destinationPath) else {
            FileOperationOutcomePresenter.failure(kind == .move ? .move : .copy, message: "No active connection to the remote server.")
            return false
        }
        let provider = connection.provider
        if kind == .move && provider is S3FileProvider {
            FileOperationOutcomePresenter.failure(.move, message: S3FileProvider.Failure.copyOnly.localizedDescription)
            return false
        }
        let destination = operation.destinationPath
        let files = operation.sourceFiles
        let panel = ProgressPanel.shared
        panel.showFileOp(
            icon: "arrow.up.doc.fill",
            title: operationTitle(prefix: kind == .move ? "⬆ Moving" : "⬆ Uploading", files: files),
            itemCount: files.count,
            destination: normalizedRemoteDestinationPath(destination)
        )
        panel.updateProgress(nil)
        var succeeded = 0
        var failed = 0
        var copied: [[RemoteFileItem]] = []
        let sftp = provider as? SFTPFileProvider
        for (index, file) in files.enumerated() {
            guard !panel.isCancelled else {
                panel.appendLog("⛔ Cancelled")
                break
            }
            let remotePath = remoteDestinationPath(for: file, in: destination)
            let isDirectory = file.isDirectory || file.isSymbolicDirectory
            panel.updateStatus("[\(index + 1)/\(files.count)] \(file.nameStr)")
            do {
                if let sftp {
                    var createdPaths = Set<String>()
                    try await sftp.uploadToRemote(localPath: file.urlValue.path, remotePath: remotePath, recursive: isDirectory) { path, fraction, created in
                        if let created {
                            if created && kind == .copy { createdPaths.insert(path) }
                        } else if panel.isCancelled {
                            throw CancellationError()
                        }
                        let relativePath = String(path.dropFirst(remotePath.count))
                        panel.updateStatus("[\(index + 1)/\(files.count)] \(file.nameStr)\(relativePath)")
                        panel.updateProgress((Double(index) + fraction) / Double(files.count))
                    }
                    copied += await RemoteUploadUndo.capture(createdPaths: createdPaths, provider: sftp)
                } else {
                    try await provider.uploadToRemote(localPath: file.urlValue.path, remotePath: remotePath, recursive: isDirectory)
                }
                if kind == .move {
                    let recycleStartedAt = Date()
                    try await moveLocalItemToTrash(file.urlValue)
                    log.info("[DnD] recycled '\(file.nameStr)' after upload in \(String(format: "%.2f", Date().timeIntervalSince(recycleStartedAt))) s")
                }
                panel.appendLog(isDirectory ? "📁 \(file.nameStr)/" : "📄 \(file.nameStr)")
                log.info("[DnD] uploaded '\(file.nameStr)' → '\(destinationDisplayName(destination))'")
                succeeded += 1
                panel.updateProgress(Double(succeeded + failed) / Double(files.count))
            } catch is CancellationError {
                panel.appendLog("⛔ Cancelled")
                break
            } catch {
                let message = humanReadableRemoteUploadError(error, targetPath: remotePath)
                log.error("[DnD] upload '\(file.nameStr)' failed: \(error.localizedDescription)")
                panel.appendLog("❌ \(file.nameStr): \(message)")
                failed += 1
                panel.updateProgress(Double(succeeded + failed) / Double(files.count))
            }
        }
        finishRemoteProgress(panel, succeeded: succeeded, failed: failed, total: files.count, verb: "uploaded")
        if succeeded > 0 {
            let undo = RemoteUploadUndo.make(snapshots: copied, destination: destination) { [weak appState, weak self] in
                guard let appState, let self else { return }
                await self.refreshAffectedPanels(appState: appState, operation: operation, refreshSource: false)
            }
            FileOperationOutcomePresenter.success(
                kind == .move ? .move : .copy,
                itemCount: succeeded,
                resultURL: destination,
                undo: undo,
                historyOnly: true
            )
        }
        await refreshAffectedPanels(appState: appState, operation: operation)
        return !panel.isCancelled && succeeded == files.count
    }

    // MARK: - Remote Download
    func performRemoteDownload(
        _ kind: FileTransferAction,
        operation: FileTransferOperation,
        appState: AppState
    ) async {
        guard let operationLease = ProgressOperationGate.shared.acquire("remote-download") else { return }
        defer { ProgressOperationGate.shared.release(operationLease) }
        guard let sourceSide = operation.sourcePanelSide,
              let connection = RemoteConnectionManager.shared.connection(for: appState.url(for: sourceSide)) else {
            log.error("[DnD] remote download — no active connection")
            return
        }
        let destination = operation.destinationPath
        let provider = connection.provider
        if kind == .move && provider is S3FileProvider {
            FileOperationOutcomePresenter.failure(.move, message: S3FileProvider.Failure.copyOnly.localizedDescription)
            return
        }
        let panel = ProgressPanel.shared
        let files = operation.sourceFiles
        panel.showFileOp(
            icon: "arrow.down.doc.fill",
            title: operationTitle(prefix: kind == .move ? "⬇ Moving" : "⬇ Downloading", files: files),
            itemCount: files.count,
            destination: destination.path
        )
        panel.updateProgress(nil)
        var succeeded = 0
        var failed = 0
        var firstFailure: String?
        for (index, file) in files.enumerated() {
            guard !panel.isCancelled else {
                panel.appendLog("⛔ Cancelled")
                break
            }
            let finalURL = destination.appendingPathComponent(file.nameStr)
            let stagingURL = stagingDownloadURL(for: finalURL)
            panel.updateStatus("[\(index + 1)/\(files.count)] \(file.nameStr)")
            do {
                if file.isDirectory {
                    try await provider.downloadToLocal(
                        remotePath: file.pathStr,
                        localPath: stagingURL.path,
                        recursive: true
                    )
                } else {
                    let temporaryURL = try await provider.downloadFile(remotePath: file.pathStr)
                    try FileManager.default.moveItem(at: temporaryURL, to: stagingURL)
                }
                try installStagedDownload(at: stagingURL, to: finalURL)
                if kind == .move {
                    try await provider.deleteItem(at: file.urlValue.path, recursive: file.isDirectory)
                }
                panel.appendLog(downloadLogLine(for: file, at: finalURL))
                log.info("[DnD] downloaded '\(file.nameStr)' → '\(destination.lastPathComponent)'")
                succeeded += 1
                panel.updateProgress(Double(succeeded + failed) / Double(files.count))
            } catch {
                try? FileManager.default.removeItem(at: stagingURL)
                log.error("[DnD] download '\(file.nameStr)' failed: \(error.localizedDescription)")
                panel.appendLog("❌ \(file.nameStr): \(error.localizedDescription)")
                if firstFailure == nil {
                    firstFailure = "\(file.nameStr): \(error.localizedDescription)"
                }
                failed += 1
                panel.updateProgress(Double(succeeded + failed) / Double(files.count))
            }
        }
        finishRemoteProgress(panel, succeeded: succeeded, failed: failed, total: files.count, verb: "downloaded")
        if let firstFailure {
            FileOperationOutcomePresenter.failure(kind == .move ? .move : .copy, message: firstFailure)
        }
        await refreshAffectedPanels(appState: appState, operation: operation, refreshSource: kind == .move)
    }

    private func operationTitle(prefix: String, files: [CustomFile]) -> String {
        let totalSize = files.reduce(Int64(0)) { $0 + $1.sizeInBytes }
        let size = ByteCountFormatter.string(fromByteCount: totalSize, countStyle: .file)
        return "\(prefix) \(files.count) item(s) — \(size)"
    }

    private func normalizedRemoteDestinationPath(_ destination: URL) -> String {
        destination.path.isEmpty ? "/" : destination.path
    }

    func destinationDisplayName(_ destination: URL) -> String {
        let normalizedPath = normalizedRemoteDestinationPath(destination)
        if normalizedPath == "/" { return "/" }
        return destination.lastPathComponent.isEmpty ? normalizedPath : destination.lastPathComponent
    }

    private func remoteDestinationPath(for file: CustomFile, in destination: URL) -> String {
        let destinationPath = normalizedRemoteDestinationPath(destination)
        return destinationPath == "/" ? "/\(file.nameStr)" : destinationPath + "/\(file.nameStr)"
    }

    private func humanReadableRemoteUploadError(_ error: Error, targetPath: String) -> String {
        let message = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowercased = message.lowercased()
        if lowercased.contains("permission") || lowercased.contains("access denied") {
            return "Server denied upload to '\(targetPath)'. Check write permissions for that remote folder."
        }
        if lowercased.contains("citadel.sftpmessage.status error 1") {
            return "Server rejected upload to '\(targetPath)'. This usually means the folder is read-only or does not allow file creation."
        }
        return message
    }

    private func moveLocalItemToTrash(_ url: URL) async throws {
        _ = try await FileRecycleService.recycle(url)
    }

    private func stagingDownloadURL(for finalURL: URL) -> URL {
        finalURL.deletingLastPathComponent()
            .appendingPathComponent(".mimi-download-\(UUID().uuidString)", isDirectory: false)
    }

    private func installStagedDownload(at stagingURL: URL, to finalURL: URL) throws {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: finalURL.path) else {
            try fileManager.moveItem(at: stagingURL, to: finalURL)
            return
        }
        let backupURL = finalURL.deletingLastPathComponent()
            .appendingPathComponent(".mimi-backup-\(UUID().uuidString)", isDirectory: false)
        try fileManager.moveItem(at: finalURL, to: backupURL)
        do {
            try fileManager.moveItem(at: stagingURL, to: finalURL)
            try fileManager.removeItem(at: backupURL)
        } catch {
            if fileManager.fileExists(atPath: finalURL.path) {
                try? fileManager.removeItem(at: finalURL)
            }
            try? fileManager.moveItem(at: backupURL, to: finalURL)
            throw error
        }
    }

    private func downloadLogLine(for file: CustomFile, at finalURL: URL) -> String {
        if file.isDirectory { return "📁 \(file.nameStr)/" }
        let attributes = try? FileManager.default.attributesOfItem(atPath: finalURL.path)
        let byteCount = attributes?[.size] as? Int64 ?? 0
        let size = ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file)
        return "📄 \(file.nameStr) (\(size))"
    }

    private func finishRemoteProgress(
        _ panel: ProgressPanel,
        succeeded: Int,
        failed: Int,
        total: Int,
        verb: String
    ) {
        if panel.isCancelled {
            panel.finish(success: false, message: "⏹ Cancelled — \(succeeded)/\(total)")
        } else if failed > 0 {
            panel.finish(success: false, message: "⚠️ \(succeeded) ok, \(failed) failed", autoClose: false)
        } else {
            panel.finish(success: true, message: "✅ \(succeeded) item(s) \(verb)")
        }
    }
}
