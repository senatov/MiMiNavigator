// FileOpsEngine+SinglePass.swift
// MiMiNavigator
//
// Description: Hybrid copy/move without a tree pre-scan.
//   - Plain files: plan built from a parallel top-level probe (O(selected items),
//     not O(tree)); existing strategies execute it unchanged.
//   - Directories: single-pass walk fused with copying — dynamic totals grow as
//     entries are discovered, conflicts resolve at encounter, free space is
//     re-checked periodically, cancellation propagates through the walk.

import Foundation

// MARK: - Known Item Info
/// Panel-provided item metadata; lets the probe skip stats for listed items.
struct KnownItemInfo: Sendable {
    let size: Int64
    let isDirectory: Bool
}

// MARK: - Item Probe
extension FileOpsEngine {

    struct ProbeResult {
        let entries: [(url: URL, size: Int64, isDirectory: Bool)]
        var hasDirectories: Bool { entries.contains { $0.isDirectory } }
        /// Lower bound for the upfront free-space check (directories unknown yet).
        var knownFileBytes: Int64 { entries.filter { !$0.isDirectory }.reduce(Int64(0)) { $0 + $1.size } }
    }

    /// Stats only the selected top-level items — never walks into directories.
    func probeItems(_ items: [URL], known: [URL: KnownItemInfo]?) async -> ProbeResult {
        guard !items.isEmpty else { return ProbeResult(entries: []) }
        var stated: [URL: (size: Int64, isDirectory: Bool)] = [:]
        let unknown = items.filter { known?[$0] == nil }
        if !unknown.isEmpty {
            await withTaskGroup(of: (URL, Int64, Bool).self) { group in
                for item in unknown {
                    group.addTask(priority: .userInitiated) {
                        let fm = FileManager.default
                        var isDir: ObjCBool = false
                        guard fm.fileExists(atPath: item.path, isDirectory: &isDir) else {
                            return (item, 0, false)
                        }
                        guard !isDir.boolValue else { return (item, 0, true) }
                        let size = (try? item.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                        return (item, Int64(size), false)
                    }
                }
                for await (url, size, isDir) in group { stated[url] = (size, isDir) }
            }
        }
        let entries = items.map { url -> (url: URL, size: Int64, isDirectory: Bool) in
            if let info = known?[url] {
                return (url, info.isDirectory ? 0 : info.size, info.isDirectory)
            }
            if let stat = stated[url] {
                return (url, stat.isDirectory ? 0 : stat.size, stat.isDirectory)
            }
            return (url, 0, false)
        }
        return ProbeResult(entries: entries)
    }

    /// Manifest for plain-file selections — no tree walk, no scan machinery.
    func buildFileOnlyPlan(items: [URL], destination: URL, probe: ProbeResult) -> FileOpPlan {
        let entries = probe.entries.map {
            DirScanResult.FileEntry(url: $0.url, relativePath: $0.url.lastPathComponent, size: $0.size, isDirectory: false)
        }
        let total = probe.entries.reduce(Int64(0)) { $0 + $1.size }
        let maxFile = probe.entries.map(\.size).max() ?? 0
        let scan = DirScanResult(
            totalBytes: total, fileCount: items.count, maxDepth: 0,
            maxFileSize: maxFile, flatList: entries)
        let strategy = FileOpStrategy.detect(scan: scan)
        return FileOpPlan(
            items: items, destination: destination, strategy: strategy,
            totalBytes: total, fileCount: items.count, flatList: entries)
    }
}

// MARK: - Single-Pass Engine

extension FileOpsEngine {

    /// MainActor-only stop flag shared across the recursive walk.
    private final class StopFlag {
        var stop = false
    }

    private static let walkBatchSize = 64
    private static let walkConcurrency = 8
    private static let freeSpaceCheckBytes: Int64 = 256 * 1024 * 1024
    private static let freeSpaceMargin: Int64 = 32 * 1024 * 1024

    /// Copies (or cross-volume moves) items in one pass: directories are walked
    /// and copied simultaneously; totals grow as entries are discovered.
    func executeSinglePass(
        items: [URL],
        destination: URL,
        operation: FileOpType,
        progress: FileOpProgress,
        probe: ProbeResult,
        topLevelName: String? = nil
    ) async throws {
        let stop = StopFlag()
        var memorized: ConflictResolution? = nil
        var bytesSinceSpaceCheck: Int64 = 0
        // Seed totals with what the probe already knows (leaf files only).
        let seededFiles = probe.entries.filter { !$0.isDirectory }.count
        progress.addDiscovered(files: seededFiles, bytes: probe.knownFileBytes)
        for entry in probe.entries {
            if progress.cancelToken.isCancelled || stop.stop { break }
            if entry.isDirectory {
                let name = topLevelName ?? entry.url.lastPathComponent
                try await walkDirectory(
                    source: entry.url,
                    targetDir: destination.appendingPathComponent(name),
                    operation: operation, progress: progress, memorized: &memorized,
                    stop: stop, bytesSinceSpaceCheck: &bytesSinceSpaceCheck, destination: destination)
            } else {
                try await copyFileBatch(
                    files: [(entry.url, entry.size)], targetDir: destination,
                    operation: operation, progress: progress, memorized: &memorized,
                    stop: stop, bytesSinceSpaceCheck: &bytesSinceSpaceCheck, destination: destination)
            }
        }
    }

    // MARK: - Directory Walk

    private func walkDirectory(
        source: URL,
        targetDir: URL,
        operation: FileOpType,
        progress: FileOpProgress,
        memorized: inout ConflictResolution?,
        stop: StopFlag,
        bytesSinceSpaceCheck: inout Int64,
        destination: URL
    ) async throws {
        if progress.cancelToken.isCancelled || stop.stop { return }
        await Task.detached(priority: .userInitiated) {
            try? FileManager.default.createDirectory(at: targetDir, withIntermediateDirectories: true)
        }.value
        let entries = await Self.listEntries(source)
        let files = entries.filter { !$0.isDirectory }.map { ($0.url, $0.size) }
        let dirs = entries.filter { $0.isDirectory }
        progress.addDiscovered(files: files.count, bytes: files.reduce(Int64(0)) { $0 + $1.1 })
        try await copyFileBatch(
            files: files, targetDir: targetDir, operation: operation, progress: progress,
            memorized: &memorized, stop: stop, bytesSinceSpaceCheck: &bytesSinceSpaceCheck,
            destination: destination)
        for dir in dirs {
            if progress.cancelToken.isCancelled || stop.stop { return }
            try await walkDirectory(
                source: dir.url,
                targetDir: targetDir.appendingPathComponent(dir.url.lastPathComponent),
                operation: operation, progress: progress, memorized: &memorized,
                stop: stop, bytesSinceSpaceCheck: &bytesSinceSpaceCheck, destination: destination)
        }
        // Move: post-order source removal — succeeds only when the dir is empty
        // (skipped files keep it alive, which is correct).
        if operation == .move && !progress.cancelToken.isCancelled && !stop.stop {
            await Task.detached(priority: .utility) {
                try? FileManager.default.removeItem(at: source)
            }.value
        }
    }

    /// One detached hop per directory: entries with isDirectory/size; packages stay
    /// opaque (copied whole via performIO) exactly like the manifest path treated them.
    nonisolated static func listEntries(_ dir: URL) async -> [(url: URL, size: Int64, isDirectory: Bool)] {
        await Task.detached(priority: .userInitiated) { collectEntries(dir) }.value
    }

    /// Sync helper: direct children only — recursion is walkDirectory's job.
    /// (FileManager.enumerator(at:) is recursive and caused duplicate flat copies.)
    private nonisolated static func collectEntries(_ dir: URL) -> [(url: URL, size: Int64, isDirectory: Bool)] {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.fileSizeKey, .isDirectoryKey, .isPackageKey]
        guard let urls = try? fm.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: keys, options: []
        ) else { return [] }
        var result: [(url: URL, size: Int64, isDirectory: Bool)] = []
        for url in urls {
            if DirSizeCalculator.isServiceMetadataItem(url) { continue }
            let vals = try? url.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey, .isPackageKey])
            let isDir = vals?.isDirectory ?? false
            let isPkg = vals?.isPackage ?? false
            if isDir && isPkg {
                // Packages stay opaque: copied whole via performIO, sized by a subtree walk.
                result.append((url, DirSizeCalculator.directoryTotalSize(at: url, fm: fm), false))
            } else if isDir {
                result.append((url, 0, true))
            } else {
                result.append((url, Int64(vals?.fileSize ?? 0), false))
            }
        }
        return result
    }

    // MARK: - File Batch

    private func copyFileBatch(
        files: [(url: URL, size: Int64)],
        targetDir: URL,
        operation: FileOpType,
        progress: FileOpProgress,
        memorized: inout ConflictResolution?,
        stop: StopFlag,
        bytesSinceSpaceCheck: inout Int64,
        destination: URL
    ) async throws {
        var index = 0
        while index < files.count {
            if progress.cancelToken.isCancelled || stop.stop { return }
            let end = min(index + Self.walkBatchSize, files.count)
            let chunk = files[index..<end]
            index = end
            // Conflict resolution stays serial on MainActor (memorized apply-to-all).
            // Fast path: no existing destination means no conflict — skip the async
            // dialog machinery entirely (identical outcome, no actor hops).
            var resolved: [(source: URL, target: URL, size: Int64)] = []
            for file in chunk {
                if progress.cancelToken.isCancelled || stop.stop { return }
                let prospective = targetDir.appendingPathComponent(file.url.lastPathComponent)
                if !FileManager.default.fileExists(atPath: prospective.path) {
                    resolved.append((file.url, prospective, file.size))
                    continue
                }
                let remaining = max(0, progress.totalFiles - progress.processedFiles)
                let (target, skip, shouldStop) = try await resolveConflictIfNeeded(
                    source: file.url, destination: targetDir, operation: operation,
                    remaining: remaining, progress: progress, memorized: &memorized)
                if shouldStop { stop.stop = true; return }
                if skip {
                    progress.fileSkipped(name: file.url.lastPathComponent)
                    continue
                }
                resolved.append((file.url, target, file.size))
            }
            guard !resolved.isEmpty else { continue }
            // Parallel copy, bounded concurrency. Outcomes are collected on the
            // MainActor via group.next() — no per-file MainActor.run hops.
            let token = progress.cancelToken
            var outcomes: [(entry: (source: URL, target: URL, size: Int64), result: IOResult)] = []
            try await withThrowingTaskGroup(of: (entry: (source: URL, target: URL, size: Int64), result: IOResult).self) { group in
                var running = 0
                for entry in resolved {
                    if token.isCancelled || stop.stop { break }
                    if running >= Self.walkConcurrency {
                        if let done = try await group.next() { outcomes.append(done) }
                        running -= 1
                    }
                    progress.setCurrentFile(entry.source.path)
                    group.addTask(priority: .userInitiated) {
                        let outcome = await Self.copyOneDetached(
                            source: entry.source, target: entry.target, size: entry.size,
                            operation: operation, token: token, progress: progress)
                        return (entry, outcome)
                    }
                    running += 1
                }
                while let done = try await group.next() {
                    outcomes.append(done)
                }
            }
            // Single MainActor pass applying all batch outcomes.
            for (entry, outcome) in outcomes {
                if token.isCancelled { break }
                if outcome.succeeded {
                    if operation == .copy {
                        progress.recordCompletedTransfer(from: entry.source, to: entry.target)
                    }
                    if operation == .move {
                        try? FileManager.default.removeItem(at: entry.source)
                    }
                    progress.fileCompleted(name: entry.source.lastPathComponent, success: true)
                    progress.add(bytes: outcome.bytes)
                } else if let diagnostic = outcome.diagnostic {
                    recordFailure(diagnostic, progress: progress)
                }
            }
            // Periodic free-space re-check during long walks.
            bytesSinceSpaceCheck += resolved.reduce(Int64(0)) { $0 + $1.size }
            if bytesSinceSpaceCheck >= Self.freeSpaceCheckBytes {
                bytesSinceSpaceCheck = 0
                if let free = await availableSpace(at: destination), free < Self.freeSpaceMargin {
                    recordFailure(
                        FileOperationDiagnostics.make(
                            operation: operation, source: destination, target: destination,
                            error: FileOpError.failed("Insufficient free space on destination")),
                        progress: progress)
                    stop.stop = true
                    return
                }
            }
        }
    }

    // MARK: - One File, Detached

    /// Returns the shared IOResult so failures keep full diagnostics.
    /// Directories (packages) always go through performIO — FileManager copies
    /// them whole; only regular large files use the streaming path.
    private nonisolated static func copyOneDetached(
        source: URL,
        target: URL,
        size: Int64,
        operation: FileOpType,
        token: CancelToken,
        progress: FileOpProgress
    ) async -> IOResult {
        if token.isCancelled {
            return .fail(FileOperationDiagnostics.make(
                operation: operation, source: source, target: target, error: FileOpError.cancelled))
        }
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: source.path, isDirectory: &isDir), isDir.boolValue {
            return performIO(from: source, to: target, operation: operation)
        }
        guard size > FileOpStrategy.largeFileThreshold else {
            return performIO(from: source, to: target, operation: operation)
        }
        // Large regular files: stream with live byte progress. The consumer is
        // awaited before returning so byte counts are always settled (no racing Tasks).
        let bytesChannel = AsyncStream<Int64>.makeStream()
        let copyTask = Task.detached(priority: .userInitiated) {
            Self.performStreamCopy(
                from: source, to: target,
                isCancelled: { token.isCancelled },
                onChunk: { bytesChannel.continuation.yield($0) })
        }
        let consumer = Task { @MainActor in
            for await chunk in bytesChannel.stream {
                progress.add(bytes: chunk)
            }
        }
        let result = await copyTask.value
        bytesChannel.continuation.finish()
        await consumer.value
        switch result {
        case .success:
            return .ok(0) // bytes were already reported by the consumer
        case .failure(let error):
            if case .cancelled = error {
                try? FileManager.default.removeItem(at: target)
            }
            return .fail(FileOperationDiagnostics.make(
                operation: operation, source: source, target: target, error: error))
        }
    }
}
