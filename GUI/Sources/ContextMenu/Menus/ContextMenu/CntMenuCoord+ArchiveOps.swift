//
//  CntMenuCoord+ArchiveOps.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 30.03.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//  Description: Pack files into archive — shows ProgressPanel, runs ArchiveService,
//               handles errors with ErrorAlertService popup, refreshes panel after.

import AppKit
import FileModelKit
import Foundation

extension CntMenuCoord {

    // MARK: - Pack (Archive with options)
    /// Pack files into archive — shows ProgressPanel, supports cancel + rollback.
    func performPack(
        files: [CustomFile],
        archiveName: String,
        format: ArchiveFormat,
        destination: URL,
        deleteSource: Bool = false,
        compressionLevel: CompressionLevel = .normal,
        password: String? = nil,
        appState: AppState
    ) async {
        guard let operationLease = ProgressOperationGate.shared.acquire("pack") else { return }
        defer { ProgressOperationGate.shared.release(operationLease) }
        let fullName = "\(archiveName).\(format.fileExtension)"
        log.info("[Pack] \(#function) start — '\(fullName)' files=\(files.count) dest='\(destination.path)' level=\(compressionLevel) deleteSource=\(deleteSource) encrypted=\(password != nil)")
        isProcessing = true
        defer {
            isProcessing = false
            activeDialog = nil
        }
        let progressPanel = ProgressPanel.shared
        let handle = ActiveArchiveProcess()

        // show progress HUD
        await MainActor.run {
            progressPanel.showPacking(
                archiveName: fullName,
                destinationPath: destination.path,
                fileCount: files.count,
                cancelHandler: { [handle] in
                    log.info("[Pack] user cancelled — terminating process")
                    handle.terminate()
                }
            )
        }

        // run actual archive creation
        let sourceURLs = files.map(\.urlValue)
        do {
            let archiveURL = try await ArchiveService.shared.createArchive(
                from: sourceURLs,
                to: destination,
                archiveName: archiveName,
                format: format,
                compressionLevel: compressionLevel,
                password: password,
                verification: UserPreferences.shared.archiveVerification(for: format),
                onProgress: { line in
                    Task { @MainActor in
                        progressPanel.appendLog(line)
                    }
                },
                processHandle: handle
            )
            log.info("[Pack] done — '\(archiveURL.lastPathComponent)'")

            // delete source files if requested
            if deleteSource {
                for url in sourceURLs {
                    try handle.checkCancellation()
                    do {
                        _ = try await FileRecycleService.recycle(url)
                        log.debug("[Pack] trashed source: \(url.lastPathComponent)")
                    } catch {
                        log.warning("[Pack] trash failed: \(url.lastPathComponent) — \(error.localizedDescription)")
                    }
                }
            }

            await MainActor.run {
                progressPanel.finish(success: true, message: "✅ Packed → \(archiveURL.lastPathComponent)")
                FileOperationOutcomePresenter.success(.pack, resultURL: archiveURL, displayName: archiveURL.lastPathComponent)
            }
            await refreshAfterArchiveOp(appState: appState, destination: destination, archiveURL: archiveURL)
        } catch is CancellationError {
            log.info("[Pack] cancelled by user")
            await MainActor.run {
                progressPanel.finish(success: false, message: "⏹ Packing cancelled")
                FileOperationOutcomePresenter.cancelled(.pack)
            }
        } catch {
            if progressPanel.isCancelled {
                log.info("[Pack] cancelled by user — \(error.localizedDescription)")
                await MainActor.run {
                    progressPanel.finish(success: false, message: "⏹ Packing cancelled")
                    FileOperationOutcomePresenter.cancelled(.pack)
                }
            } else {
                log.error("[Pack] FAILED — \(error.localizedDescription)")
                await MainActor.run {
                    progressPanel.appendLog("Failed: \(error.localizedDescription)")
                    progressPanel.finish(success: false, message: "❌ Could not create \(fullName)")
                    FileOperationOutcomePresenter.failure(.pack, error: error)
                }
            }
        }
    }

    // MARK: - Refresh after archive op

    /// Refresh panels that show the destination or source directory
    func refreshAfterArchiveOp(appState: AppState, destination: URL, archiveURL: URL) async {
        let destPath = destination.path
        let leftPath = await MainActor.run { appState.path(for: .left) }
        let rightPath = await MainActor.run { appState.path(for: .right) }
        logCreatedArchiveSize(archiveURL)
        // refresh whichever panel(s) show the destination dir
        if leftPath == destPath {
            await appState.scanner.forceRefreshAfterFileOp(side: .left)
            await MainActor.run {
                AutoFitScheduler.shared.scheduleContentFit(
                    panel: .left,
                    appState: appState,
                    reason: "archive-created \(archiveURL.lastPathComponent)"
                )
            }
            log.debug("[Pack] refreshed left panel after pack")
        }
        if rightPath == destPath {
            await appState.scanner.forceRefreshAfterFileOp(side: .right)
            await MainActor.run {
                AutoFitScheduler.shared.scheduleContentFit(
                    panel: .right,
                    appState: appState,
                    reason: "archive-created \(archiveURL.lastPathComponent)"
                )
            }
            log.debug("[Pack] refreshed right panel after pack")
        }
    }

    private func logCreatedArchiveSize(_ archiveURL: URL) {
        do {
            let attrs = try FileManager.default.attributesOfItem(atPath: archiveURL.path)
            let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
            log.info("[ArchiveRefresh] created='\(archiveURL.lastPathComponent)' size=\(size) path='\(archiveURL.path)'")
        } catch {
            log.warning("[ArchiveRefresh] size check failed for '\(archiveURL.lastPathComponent)': \(error.localizedDescription)")
        }
    }
}
