// FileOpsEngine+Copy.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 22.05.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Copy implementation — hybrid routing. Plain-file selections build
//   their manifest from a top-level probe (no tree scan); selections containing
//   directories run the single-pass walk+copy engine with dynamic totals.

import Foundation

// MARK: - Copy Implementation

extension FileOpsEngine {

    // MARK: - Perform Copy

    func performCopy(
        items: [URL],
        to destination: URL,
        known: [URL: KnownItemInfo]? = nil
    ) async throws -> FileOpProgress {
        let progress = createProgress(items: items, type: .copy, destination: destination)
        showPanel(progress: progress, itemCount: items.count, operation: "copy")
        if destinationIsReadOnly(destination) {
            reportReadOnlyDestination(progress: progress, destination: destination, operation: .copy)
            return progress
        }
        let token = progress.cancelToken
        // Probe stats only the selected top-level items — never walks into directories.
        let probe = await probeItems(items, known: known)
        if progress.isCancelled { return progress }

        // Plain files only: manifest from the probe, existing strategies execute it.
        if !probe.hasDirectories {
            let plan = buildFileOnlyPlan(items: items, destination: destination, probe: probe)
            let missingBytes = plan.flatList.reduce(Int64(0)) { total, entry in
                guard !fm.fileExists(atPath: destination.appendingPathComponent(entry.relativePath).path) else { return total }
                return total + entry.size
            }
            if let freeBytes = await availableSpace(at: destination), missingBytes > freeBytes {
                reportInsufficientSpace(progress: progress, required: missingBytes, available: freeBytes)
                return progress
            }
            progress.setTotals(files: plan.fileCount, bytes: plan.totalBytes)
            return try await executeWithPanel(plan: plan, operation: .copy, existingProgress: progress)
        }

        // Directories present: single-pass walk+copy with dynamic totals.
        // Only measured leaf bytes justify an upfront rejection; cache estimates
        // guide progress but cannot prove that the destination lacks space.
        let knownBytes = probe.knownFileBytes
        if let freeBytes = await availableSpace(at: destination), knownBytes > freeBytes {
            reportInsufficientSpace(progress: progress, required: knownBytes, available: freeBytes)
            return progress
        }
        guard !token.isCancelled else { return progress }
        defer { progress.complete() }
        progress.updateStatusOnly("Copying…")
        try await executeSinglePass(
            items: items, destination: destination, operation: .copy,
            progress: progress, probe: probe)
        return progress
    }

    // MARK: - Insufficient Space Report

    func reportReadOnlyDestination(progress: FileOpProgress, destination: URL, operation: FileOpType) {
        progress.fileCompleted(
            name: "Destination",
            success: false,
            error: "Destination volume is read-only: \(destination.path). No files were \(operation == .copy ? "copied" : "moved")."
        )
        progress.complete()
    }

    private func reportInsufficientSpace(progress: FileOpProgress, required: Int64, available: Int64) {
        let requiredText = ByteCountFormatter.string(fromByteCount: required, countStyle: .file)
        let availableText = ByteCountFormatter.string(fromByteCount: available, countStyle: .file)
        progress.fileCompleted(
            name: "Destination",
            success: false,
            error: "Insufficient free space. Required: \(requiredText); available: \(availableText). No files were copied."
        )
        progress.complete()
    }
}
