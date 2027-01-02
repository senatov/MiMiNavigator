// DirectorySizeNativeCalculator.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 06.05.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Native directory size calculations for DirectorySizeService.

import Darwin
import Foundation

// MARK: - Directory Size Scan Result
enum DirectorySizeScanResult: Sendable {
    case exact(Int64)
    case stale(Int64)
    /// Fresh scan whose tree changed while walking — display as approximate.
    case approximate(Int64)
    case throttled
    case unavailable
    case budgetExceeded
    case cancelled

    var size: Int64 {
        switch self {
        case let .exact(size), let .stale(size), let .approximate(size): return size
        default: return DirectorySizeService.unavailableSize
        }
    }

    var status: String {
        switch self {
        case .exact: "exact"
        case .stale: "stale"
        case .approximate: "approximate"
        case .throttled: "throttled"
        case .unavailable: "unavailable"
        case .budgetExceeded: "budget"
        case .cancelled: "cancelled"
        }
    }

    var isBudgetExceeded: Bool {
        if case .budgetExceeded = self { return true }
        return false
    }

    var isCancelled: Bool {
        if case .cancelled = self { return true }
        return false
    }
}

// MARK: - Directory Size Native Calculator
enum DirectorySizeNativeCalculator {
    private static let maximumEntryCount = 200_000
    private static let maximumDuration: TimeInterval = 8
    private static let fallbackMaximumEntryCount = 500_000
    private static let fallbackMaximumDuration: TimeInterval = 20
    private static let autoreleaseBatchSize = 512

    // MARK: - Shallow Size
    static func shallowSize(_ url: URL) -> Int64 {
        var total: Int64 = 0
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey]
        guard
            let children = try? FileManager.default.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: Array(keys),
                options: []
            )
        else {
            log.warning("[DirectorySizeService] shallowSize failed to list directory: '\(url.path)'")
            return DirectorySizeService.unavailableSize
        }
        var failedCount = 0
        for child in children {
            guard let values = try? child.resourceValues(forKeys: keys) else {
                failedCount += 1
                continue
            }
            guard values.isRegularFile == true else { continue }
            total += Int64(values.fileSize ?? 0)
        }
        if failedCount > 0 {
            log.debug("[DirectorySizeService] shallowSize path='\(url.path)' children=\(children.count) failedResourceValues=\(failedCount)")
        }
        return total
    }

    // MARK: - Directory Size
    static func directorySize(_ url: URL, cancellation: DirectorySizeCancellationState) -> DirectorySizeScanResult {
        directorySize(
            url,
            cancellation: cancellation,
            maximumEntryCount: maximumEntryCount,
            maximumDuration: maximumDuration
        )
    }

    // MARK: - Bounded Directory Size
    static func directorySize(
        _ url: URL,
        cancellation: DirectorySizeCancellationState,
        maximumEntryCount: Int,
        maximumDuration: TimeInterval
    ) -> DirectorySizeScanResult {
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            log.warning("[DirectorySizeService] directorySize skipped unreadable: '\(url.path)'")
            return .unavailable
        }
        return fullRecursive(
            url,
            cancellation: cancellation,
            options: [],
            maximumEntryCount: maximumEntryCount,
            maximumDuration: maximumDuration,
            mode: "standard"
        )
    }

    // MARK: - Fallback Directory Size
    static func fallbackDirectorySize(_ url: URL, cancellation: DirectorySizeCancellationState) -> Int64 {
        fullRecursive(
            url,
            cancellation: cancellation,
            options: [],
            maximumEntryCount: fallbackMaximumEntryCount,
            maximumDuration: fallbackMaximumDuration,
            mode: "fallback"
        ).size
    }

    // MARK: - Full Recursive
    private static func fullRecursive(
        _ url: URL,
        cancellation: DirectorySizeCancellationState,
        options: FileManager.DirectoryEnumerationOptions,
        maximumEntryCount: Int,
        maximumDuration: TimeInterval,
        mode: String
    ) -> DirectorySizeScanResult {
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            log.warning("[DirectorySizeService] fullRecursive skipped unreadable: '\(url.path)' mode=\(mode)")
            return .unavailable
        }
        var total: Int64 = 0
        let keys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .isDirectoryKey,
            .isSymbolicLinkKey,
            .fileSizeKey,
        ]
        guard
            let enumerator = FileManager.default.enumerator(
                at: url,
                includingPropertiesForKeys: Array(keys),
                options: options,
                errorHandler: { fileURL, error in
                    let nsError = error as NSError
                    if nsError.code != NSFileReadNoPermissionError {
                        log.warning("[DirectorySizeService] enumerate error path='\(fileURL.path)' code=\(nsError.code) domain=\(nsError.domain) error=\(error.localizedDescription)")
                    } else {
                        log.debug("[DirectorySizeService] enumerate permission denied path='\(fileURL.path)'")
                    }
                    return true
                }
            )
        else {
            log.warning("[DirectorySizeService] enumerator creation failed path='\(url.path)' mode=\(mode)")
            return .unavailable
        }
        var countedFiles = 0
        var skippedDirs = 0
        var skippedSymlinks = 0
        var resourceValueFailures = 0
        var statFallbacks = 0
        var visitedEntries = 0
        var isFinished = false
        let startedAt = Date()
        var lastProgressLog = startedAt
        let progressLogInterval: TimeInterval = 2.0
        while !isFinished {
            let batch = autoreleasepool {
                var accumulation = SizeScanBatch()
                for _ in 0..<autoreleaseBatchSize {
                    guard let fileURL = enumerator.nextObject() as? URL else {
                        accumulation.reachedEnd = true
                        break
                    }
                    accumulation.visitedEntries += 1
                    if let values = try? fileURL.resourceValues(forKeys: keys) {
                        accumulation.append(accumulatedSize(from: values, path: fileURL.path))
                    } else {
                        accumulation.resourceValueFailures += 1
                        if resourceValueFailures <= 5 || resourceValueFailures % 100 == 0 {
                            log.warning("[DirectorySizeService] resourceValues failed path='\(fileURL.path)' count=\(resourceValueFailures)")
                        }
                        if let statSize = statLogicalSize(path: fileURL.path) {
                            accumulation.statFallbacks += 1
                            accumulation.countedFiles += 1
                            accumulation.total += statSize
                        } else {
                            if statFallbacks <= 5 {
                                log.warning("[DirectorySizeService] stat fallback failed path='\(fileURL.path)'")
                            }
                        }
                    }
                }
                return accumulation
            }
            total += batch.total
            countedFiles += batch.countedFiles
            skippedDirs += batch.skippedDirs
            skippedSymlinks += batch.skippedSymlinks
            resourceValueFailures += batch.resourceValueFailures
            statFallbacks += batch.statFallbacks
            visitedEntries += batch.visitedEntries
            isFinished = batch.reachedEnd

            let now = Date()
            if now.timeIntervalSince(lastProgressLog) >= progressLogInterval && !isFinished {
                lastProgressLog = now
                let elapsed = String(format: "%.1f", now.timeIntervalSince(startedAt))
                log.info("[DirectorySizeService] progress mode=\(mode) path='\(url.path)' entries=\(visitedEntries) files=\(countedFiles) elapsed=\(elapsed)s")
            }

            if cancellation.isCancelled {
                log.debug("[DirectorySizeService] fullRecursive cancelled mode=\(mode) path='\(url.path)' entries=\(visitedEntries) elapsed=\(String(format: "%.3f", Date().timeIntervalSince(startedAt)))s")
                return .cancelled
            }
            if !isFinished && (visitedEntries >= maximumEntryCount || Date().timeIntervalSince(startedAt) >= maximumDuration) {
                let elapsed = String(format: "%.1f", Date().timeIntervalSince(startedAt))
                let reason = visitedEntries >= maximumEntryCount ? "entryLimit" : "timeLimit"
                log.warning(
                    "[DirectorySizeService] scan budget exceeded mode=\(mode) path='\(url.path)' "
                        + "reason=\(reason) entries=\(visitedEntries)/\(maximumEntryCount) elapsed=\(elapsed)s/\(maximumDuration)s "
                        + "files=\(countedFiles) skippedDirs=\(skippedDirs) skippedSymlinks=\(skippedSymlinks) rvFail=\(resourceValueFailures) statFallbacks=\(statFallbacks)"
                )
                return .budgetExceeded
            }
        }
        log.debug(
            "[DirectorySizeService] fullRecursive done mode=\(mode) path='\(url.path)' total=\(total) entries=\(visitedEntries) files=\(countedFiles) elapsed=\(String(format: "%.3f", Date().timeIntervalSince(startedAt)))s skippedDirs=\(skippedDirs) skippedSymlinks=\(skippedSymlinks) rvFail=\(resourceValueFailures) statFallbacks=\(statFallbacks)"
        )
        return .exact(total)
    }

    // MARK: - Accumulated Size
    private static func accumulatedSize(from values: URLResourceValues, path: String) -> SizeAccumulation {
        if values.isSymbolicLink == true {
            return SizeAccumulation(skippedSymlink: true)
        }
        if values.isDirectory == true {
            return SizeAccumulation(skippedDirectory: true)
        }
        guard values.isRegularFile == true else {
            return SizeAccumulation()
        }
        if let size = values.fileSize {
            return SizeAccumulation(size: Int64(size), countedFile: true)
        }
        guard let statSize = statLogicalSize(path: path) else {
            return SizeAccumulation(countedFile: true)
        }
        return SizeAccumulation(size: statSize, usedStatFallback: true, countedFile: true)
    }

    // MARK: - Stat Allocated Size
    private static func statLogicalSize(path: String) -> Int64? {
        var statbuf = stat()
        if lstat(path, &statbuf) != 0 {
            return nil
        }
        let type = statbuf.st_mode & S_IFMT
        if type == S_IFDIR || type == S_IFLNK {
            return nil
        }
        return Int64(statbuf.st_size)
    }

}

// MARK: - Size Accumulation
private struct SizeAccumulation {
    var size: Int64 = 0
    var skippedSymlink = false
    var skippedDirectory = false
    var usedStatFallback = false
    var countedFile = false
}

private struct SizeScanBatch {
    var total: Int64 = 0
    var countedFiles = 0
    var skippedDirs = 0
    var skippedSymlinks = 0
    var resourceValueFailures = 0
    var statFallbacks = 0
    var visitedEntries = 0
    var reachedEnd = false

    mutating func append(_ result: SizeAccumulation) {
        total += result.size
        countedFiles += result.countedFile ? 1 : 0
        skippedDirs += result.skippedDirectory ? 1 : 0
        skippedSymlinks += result.skippedSymlink ? 1 : 0
        statFallbacks += result.usedStatFallback ? 1 : 0
    }
}
