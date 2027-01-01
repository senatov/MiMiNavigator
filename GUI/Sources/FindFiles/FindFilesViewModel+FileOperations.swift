// FindFilesViewModel+FileOperations.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Direct single and batch operations for Find Files results.

import FindFilesKit
import Foundation

// MARK: - Find Files File Operations
extension FindFilesViewModel {
    func selectAllResults() {
        selectedResultIDs = Set(results.map(\.id))
        selectedResult = results.first
    }

    func copyPaths(for selected: [FindFilesResult]) {
        guard !selected.isEmpty else { return }
        FindFilesSystemActions.copyPaths(selected)
        InAppNoticeCenter.shared.showToast("Copied \(selected.count) path\(selected.count == 1 ? "" : "s")", scope: .findFiles, systemImage: "doc.on.clipboard.fill", tint: .blue)
    }

    func openResults(_ selected: [FindFilesResult]) {
        selected.filter { !$0.isInsideArchive }.forEach(FindFilesSystemActions.open)
    }

    func copyResults(_ selected: [FindFilesResult]) {
        Task { @MainActor [weak self] in
            guard let destination = await FindFilesOperationPresenter.chooseDestination(prompt: "Copy") else { return }
            self?.performTransfer(selected, destination: destination, move: false)
        }
    }

    func moveResults(_ selected: [FindFilesResult]) {
        Task { @MainActor [weak self] in
            guard let destination = await FindFilesOperationPresenter.chooseDestination(prompt: "Move") else { return }
            self?.performTransfer(selected, destination: destination, move: true)
        }
    }

    // MARK: - Trash Results
    func trashResults(_ selected: [FindFilesResult]) {
        let actionable = actionableResults(selected)
        Task { @MainActor [weak self] in
            guard !actionable.isEmpty, await FindFilesOperationPresenter.confirmTrash(actionable) else { return }
            let urls = actionable.map(\.fileURL)
            do {
                let progress = try await FindFilesOperationService.shared.execute(urls: urls, operation: .trash)
                self?.presentTrashOutcome(progress, for: actionable)
            } catch {
                if error is ProgressOperationError { return }
                self?.errorMessage = "Move to Trash failed: \(error.localizedDescription)"
                log.error("[FindFiles] trash failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Trash Outcome
    private func presentTrashOutcome(_ progress: FileOpProgress, for operated: [FindFilesResult]) {
        let failedPaths = Set(progress.errors.compactMap(\.sourcePath))
        let failedURLs = operated.map(\.fileURL).filter { failedPaths.contains($0.path) }
        let moved = progress.processedFiles - progress.errors.count
        if moved > 0 {
            removeMissingResults(from: operated.filter { !failedPaths.contains($0.fileURL.path) })
        }
        let cancelled = progress.isCancelled
        if !failedURLs.isEmpty {
            InAppNoticeCenter.shared.showBanner(
                title: cancelled ? "Move to Trash cancelled" : "Move to Trash incomplete",
                message: "\(moved) moved to Trash, \(progress.errors.count) failed. See the operation window for details.",
                scope: .findFiles,
                actionTitle: "Reveal in Finder",
                action: { RevealInFinderService.shared.revealInFinder(failedURLs) }
            )
        } else if !cancelled && moved > 0 {
            InAppNoticeCenter.shared.showToast(
                "Moved \(moved) item\(moved == 1 ? "" : "s") to Trash",
                scope: .findFiles,
                systemImage: "trash.fill"
            )
        }
    }

    private func performTransfer(_ selected: [FindFilesResult], destination: URL, move: Bool) {
        let actionable = actionableResults(selected)
        guard !actionable.isEmpty else { return }
        let urls = actionable.map(\.fileURL)
        Task { @MainActor [weak self] in
            do {
                let operation = move
                    ? FindFilesOperationService.Operation.move(destination: destination)
                    : FindFilesOperationService.Operation.copy(destination: destination)
                try await FindFilesOperationService.shared.execute(urls: urls, operation: operation)
                if move {
                    self?.removeMissingResults(from: actionable)
                }
                let verb = move ? "Moved" : "Copied"
                InAppNoticeCenter.shared.showToast("\(verb) \(actionable.count) item\(actionable.count == 1 ? "" : "s")", scope: .findFiles)
            } catch {
                if error is ProgressOperationError { return }
                self?.errorMessage = "\(move ? "Move" : "Copy") failed: \(error.localizedDescription)"
                log.error("[FindFiles] transfer failed: \(error.localizedDescription)")
            }
        }
    }

    private func actionableResults(_ selected: [FindFilesResult]) -> [FindFilesResult] {
        FindFilesOperationSelection.actionableResults(from: selected)
    }

    private func removeMissingResults(from operated: [FindFilesResult]) {
        let missingIDs = Set(operated.filter {
            !FileManager.default.fileExists(atPath: $0.fileURL.path)
        }.map(\.id))
        guard !missingIDs.isEmpty else { return }
        results.removeAll { missingIDs.contains($0.id) }
        selectedResultIDs.subtract(missingIDs)
        if let selectedResult, missingIDs.contains(selectedResult.id) {
            self.selectedResult = nil
        }
    }
}
