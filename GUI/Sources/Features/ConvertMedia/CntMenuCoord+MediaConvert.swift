// CntMenuCoord+MediaConvert.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 12.04.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Media conversion dispatch from context menu coordinator

import FileModelKit
import Foundation

extension CntMenuCoord {

    /// Runs media conversion via MediaConversionService with ProgressPanel feedback.
    func performMediaConversion(
        file: CustomFile,
        targetFormat: MediaFormat,
        outputURL: URL,
        appState: AppState,
        preset: MediaConversionPreset? = nil,
        options: MediaConversionOptions = MediaConversionOptions(),
        deleteOriginal: Bool = false
    ) async {
        guard !isProcessing, let sourceFormat = resolveSourceFormat(for: file) else { return }

        logMediaConversionStart(file: file, sourceFormat: sourceFormat, targetFormat: targetFormat)
        isProcessing = true
        defer { finishMediaConversionProcessing() }

        await withMediaConversionProgress {
            do {
                try await convertMedia(
                    file: file,
                    sourceFormat: sourceFormat,
                    targetFormat: targetFormat,
                    outputURL: outputURL,
                    preset: preset,
                    options: options,
                    deleteOriginal: deleteOriginal
                )
            } catch is CancellationError {
                log.info("[MediaConvert] cancelled before output was installed")
            } catch {
                handleMediaConversionError(error)
            }
        }
        await refreshMediaConversionFolders([file.urlValue, outputURL], appState: appState)
    }

    // MARK: - Convert a selection sequentially
    func performBatchMediaConversion(files: [CustomFile], preset: MediaConversionPreset, appState: AppState) async {
        guard !isProcessing, let first = files.first,
              BatchMediaConversionMenu.presets(for: files).contains(preset),
              let sourceFormat = MediaFormat.from(extension: first.urlValue.pathExtension.lowercased()) else { return }
        isProcessing = true
        defer { finishMediaConversionProcessing() }
        var completed = 0
        var failed = 0
        await withMediaConversionProgress {
            for file in files {
                let output = file.urlValue.deletingPathExtension().appendingPathExtension(preset.targetFormat.fileExtension)
                do {
                    try await convertMedia(
                        file: file,
                        sourceFormat: sourceFormat,
                        targetFormat: preset.targetFormat,
                        outputURL: output,
                        preset: preset,
                        options: MediaConversionOptions(preserveImageMetadata: true),
                        deleteOriginal: false
                    )
                    completed += 1
                } catch is CancellationError {
                    break
                } catch {
                    failed += 1
                    log.error("[MediaConvert] Batch item \(file.nameStr): \(error.localizedDescription)")
                }
            }
        }
        await refreshMediaConversionFolders(files.map(\.urlValue), appState: appState)
        let skipped = files.count - completed - failed
        InAppNoticeCenter.shared.showToast(
            "Converted: \(completed) of \(files.count) · Failed: \(failed) · Skipped: \(skipped)",
            scope: .mediaConvert
        )
    }

    // MARK: - Show progress without taking keyboard focus
    private func withMediaConversionProgress(_ action: () async -> Void) async {
        let progress = ProgressPanel(isBackground: true)
        let id = ObjectIdentifier(progress)
        ProgressPanel.backgroundWindows[id] = progress
        await ProgressPanel.$background.withValue(progress) {
            await action()
        }
        if !progress.isVisible {
            ProgressPanel.backgroundWindows.removeValue(forKey: id)
        }
    }

    // MARK: - Refresh only panels showing an affected folder
    private func refreshMediaConversionFolders(_ urls: [URL], appState: AppState) async {
        let folders = Set(urls.map { $0.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath().path })
        for side in [FavPanelSide.left, .right] {
            let path = appState.url(for: side).standardizedFileURL.resolvingSymlinksInPath().path
            guard folders.contains(path) else { continue }
            await appState.scanner.clearCooldown(for: side)
            await appState.refreshFiles(for: side, force: true)
        }
    }

    private func resolveSourceFormat(for file: CustomFile) -> MediaFormat? {
        let fileExtension = file.urlValue.pathExtension.lowercased()
        guard let sourceFormat = MediaFormat.from(extension: fileExtension) else {
            showUnknownSourceFormatError(fileExtension)
            return nil
        }

        return sourceFormat
    }

    private func showUnknownSourceFormatError(_ fileExtension: String) {
        InAppNoticeCenter.shared.showError(
            title: "Convert Failed",
            message: "Unknown source format: .\(fileExtension)",
            scope: .mediaConvert
        )
    }

    private func logMediaConversionStart(
        file: CustomFile,
        sourceFormat: MediaFormat,
        targetFormat: MediaFormat
    ) {
        log.info(
            "[MediaConvert] starting \(sourceFormat.rawValue)→\(targetFormat.rawValue) " +
            "file='\(file.nameStr)'"
        )
    }

    private func finishMediaConversionProcessing() {
        isProcessing = false
    }

    private func convertMedia(
        file: CustomFile,
        sourceFormat: MediaFormat,
        targetFormat: MediaFormat,
        outputURL: URL,
        preset: MediaConversionPreset?,
        options: MediaConversionOptions,
        deleteOriginal: Bool
    ) async throws {
        let mediaConversionService: MediaConversionService = .shared
        let progress = ProgressPanel.shared
        let convertedURL = try await mediaConversionService.convert(
            source: file.urlValue,
            target: outputURL,
            sourceFormat: sourceFormat,
            targetFormat: targetFormat,
            preset: preset,
            options: options,
            onCancel: { [weak progress] in
                mediaConversionService.cancelActiveConversion(progress: progress)
            }
        )

        if deleteOriginal {
            _ = try await FileRecycleService.recycle(file.urlValue)
            log.info("[MediaConvert] moved original to Trash '\(file.nameStr)'")
        }

        log.info("[MediaConvert] done → '\(convertedURL.lastPathComponent)'")
    }

    private func handleMediaConversionError(_ error: Error) {
        log.error("[MediaConvert] FAILED: \(error.localizedDescription)")
        let progressPanel: ProgressPanel = .shared
        guard !progressPanel.isCancelled else { return }

        InAppNoticeCenter.shared.showError(
            title: "Conversion Failed",
            message: error.localizedDescription,
            scope: .mediaConvert
        )
    }

}
