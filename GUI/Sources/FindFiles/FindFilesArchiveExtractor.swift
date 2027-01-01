// FindFilesArchiveExtractor.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Archive extraction with progress presentation for Find Files results.

import ArchiveKit
import Foundation

// MARK: - Find Files Archive Extractor
@MainActor
enum FindFilesArchiveExtractor {
    // MARK: - Extract
    static func extract(_ archiveURL: URL) async throws -> (directory: URL, archiveURL: URL) {
        guard let operationLease = ProgressOperationGate.shared.acquire("archive-extract", scope: .findFiles) else {
            throw ProgressOperationGate.shared.rejectionError(for: "archive-extract")
        }
        defer { ProgressOperationGate.shared.release(operationLease) }
        let progressPanel = ProgressPanel.shared
        let handle = ActiveArchiveProcess()
        progressPanel.show(
            archiveName: archiveURL.lastPathComponent,
            destinationPath: archiveURL.deletingLastPathComponent().path
        )
        progressPanel.appendLine("Extracting: \(archiveURL.lastPathComponent)")
        do {
            guard let opening = try await ArchiveMismatchResolver.openArchive(
                at: archiveURL,
                onProgress: { line in
                    Task { @MainActor in progressPanel.appendLine(line) }
                },
                processHandle: handle
            ) else {
                throw ArchiveManagerError.operationCancelled
            }
            progressPanel.finish(success: true)
            return opening
        } catch {
            progressPanel.finish(success: false, details: error.localizedDescription)
            throw error
        }
    }
}
