// ArchiveMismatchResolver.swift
// MiMiNavigator
//
// Description: Confirmation and rename flow for archives whose extension contradicts their header.

import ArchiveKit
import Foundation

// MARK: - Archive Mismatch Resolver
@MainActor
enum ArchiveMismatchResolver {

    // MARK: - Mismatch Check
    static func isMismatch(_ error: Error) -> Bool {
        guard let archiveError = error as? ArchiveManagerError else { return false }
        switch archiveError {
        case .extensionMismatch:
            return true
        default:
            return false
        }
    }

    // MARK: - Open With Recovery
    static func openArchive(
        at archiveURL: URL,
        password: String? = nil,
        onProgress: ArchiveExtractor.ProgressLine? = nil,
        processHandle: ActiveArchiveProcess? = nil
    ) async throws -> (directory: URL, archiveURL: URL)? {
        var candidateURL = archiveURL
        var didRecover = false
        while true {
            do {
                let directory = try await ArchiveManager.shared.openArchive(
                    at: candidateURL,
                    password: password,
                    onProgress: onProgress,
                    processHandle: processHandle
                )
                return (directory, candidateURL)
            } catch {
                guard isMismatch(error) else { throw error }
                guard !didRecover else { throw error }
                guard let renamedURL = await renamedURL(for: error) else { return nil }
                didRecover = true
                candidateURL = renamedURL
            }
        }
    }

    // MARK: - Rename and Retry
    static func renamedURL(for error: Error) async -> URL? {
        guard let archiveError = error as? ArchiveManagerError,
              case let .extensionMismatch(archiveURL, expected, detected, suggestedURL) = archiveError
        else {
            return nil
        }
        let confirmed = await ErrorAlertService.confirm(
            title: L10n.ArchiveMismatch.title,
            message: L10n.ArchiveMismatch.message(
                archiveName: archiveURL.lastPathComponent,
                expected: expected.displayName,
                detected: detected.displayName,
                suggestedName: suggestedURL.lastPathComponent
            ),
            confirmButton: L10n.ArchiveMismatch.renameAndRetry,
            cancelButton: L10n.Button.cancel
        )
        guard confirmed else { return nil }
        do {
            let renamedURL = try await FileOpsService.shared.renameFile(
                archiveURL,
                to: suggestedURL.lastPathComponent
            )
            log.info("[Archive] corrected extension: '\(archiveURL.lastPathComponent)' -> '\(renamedURL.lastPathComponent)'")
            return renamedURL
        } catch {
            log.error("[Archive] extension correction failed: \(error.localizedDescription)")
            ErrorAlertService.show(
                title: L10n.ArchiveMismatch.renameFailedTitle,
                message: L10n.ArchiveMismatch.renameFailed(error.localizedDescription),
                style: .critical
            )
            return nil
        }
    }
}
