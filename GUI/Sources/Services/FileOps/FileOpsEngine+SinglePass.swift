// FileOpsEngine+SinglePass.swift
// MiMiNavigator
//
// Description: Hybrid copy/move without a tree pre-scan.
//   - Plain files: plan built from a parallel top-level probe (O(selected items),
//     not O(tree)); existing strategies execute it unchanged.
//   - Directories: look-ahead walk pipeline (see FileOpsEngine+WalkPipeline.swift)
//     fuses discovery with copying — dynamic totals grow ahead of the copy front,
//     conflicts resolve at encounter, free space is re-checked periodically,
//     cancellation propagates through walk and copies.

import Foundation

// MARK: - Known Item Info
/// Panel-provided item metadata; lets the probe skip stats for listed items.
struct KnownItemInfo: Sendable {
    let size: Int64
    let isDirectory: Bool
    let directorySize: Int64?
    let directorySizeIsExact: Bool
    init(size: Int64, isDirectory: Bool, directorySize: Int64? = nil, directorySizeIsExact: Bool = false) {
        self.size = size
        self.isDirectory = isDirectory
        self.directorySize = directorySize
        self.directorySizeIsExact = directorySizeIsExact
    }
}

// MARK: - Probe Entry
struct ProbeEntry: Sendable {
    let url: URL
    /// Leaf-file bytes, or the available directory-size estimate.
    let size: Int64
    let isDirectory: Bool
    let directorySizeIsExact: Bool
}

// MARK: - Item Probe
extension FileOpsEngine {

    struct ProbeResult {
        let entries: [ProbeEntry]
        var hasDirectories: Bool { entries.contains { $0.isDirectory } }
        /// Leaf files only; used by file-only plans and existing tests.
        var knownFileBytes: Int64 { entries.filter { !$0.isDirectory }.reduce(Int64(0)) { $0 + $1.size } }
        /// Recursive or shallow directory estimates already available without a tree walk.
        var knownDirectoryBytes: Int64 { entries.filter { $0.isDirectory }.reduce(Int64(0)) { $0 + $1.size } }
        var directoryEstimatesAreRecursive: Bool {
            let estimates = entries.filter { $0.isDirectory && $0.size > 0 }
            return !estimates.isEmpty && estimates.allSatisfy(\.directorySizeIsExact)
        }
    }

    /// Stats only the selected top-level items — never walks into directories.
    /// Directory seeds come from panel metadata or the existing size cache only.
    func probeItems(_ items: [URL], known: [URL: KnownItemInfo]?) async -> ProbeResult {
        guard !items.isEmpty else { return ProbeResult(entries: []) }
        var stated: [URL: ProbeEntry] = [:]
        let unknown = items.filter { known?[$0] == nil }
        if !unknown.isEmpty {
            await withTaskGroup(of: ProbeEntry.self) { group in
                for item in unknown {
                    group.addTask(priority: .userInitiated) {
                        let fm = FileManager.default
                        var isDir: ObjCBool = false
                        guard fm.fileExists(atPath: item.path, isDirectory: &isDir) else {
                            return ProbeEntry(url: item, size: 0, isDirectory: false, directorySizeIsExact: false)
                        }
                        if isDir.boolValue {
                            let cached = await DirectorySizeService.shared.cachedSizeIfAvailable(for: item)
                            return ProbeEntry(url: item, size: cached ?? 0, isDirectory: true, directorySizeIsExact: cached != nil)
                        }
                        let size = (try? item.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                        return ProbeEntry(url: item, size: Int64(size), isDirectory: false, directorySizeIsExact: false)
                    }
                }
                for await entry in group { stated[entry.url] = entry }
            }
        }
        var entries: [ProbeEntry] = []
        for url in items {
            if let info = known?[url] {
                guard info.isDirectory else {
                    entries.append(ProbeEntry(url: url, size: info.size, isDirectory: false, directorySizeIsExact: false))
                    continue
                }
                let cached: Int64?
                let isExact: Bool
                if let directorySize = info.directorySize {
                    cached = directorySize
                    isExact = info.directorySizeIsExact
                } else {
                    cached = await DirectorySizeService.shared.cachedSizeIfAvailable(for: url)
                    isExact = cached != nil
                }
                entries.append(ProbeEntry(url: url, size: cached ?? 0, isDirectory: true, directorySizeIsExact: isExact))
                continue
            }
            if let stat = stated[url] {
                entries.append(stat)
                continue
            }
            entries.append(ProbeEntry(url: url, size: 0, isDirectory: false, directorySizeIsExact: false))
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

    /// Copies (or cross-volume moves) items in one pass: a detached producer
    /// walks directories ahead of the copy front while the MainActor consumer
    /// dispatches bounded-parallel copies. Totals grow as entries are discovered.
    func executeSinglePass(
        items: [URL],
        destination: URL,
        operation: FileOpType,
        progress: FileOpProgress,
        probe: ProbeResult,
        topLevelName: String? = nil
    ) async throws {
        let token = progress.cancelToken
        guard !token.isCancelled else { return }
        // Seed totals with leaf files and any existing directory-size estimates.
        // Actual walk discovery remains separate, so estimates are never added twice.
        let seededFiles = probe.entries.filter { !$0.isDirectory }.count
        progress.beginDiscovery(
            files: seededFiles,
            bytes: probe.knownFileBytes,
            directoryEstimateBytes: probe.knownDirectoryBytes,
            directoryEstimatesAreRecursive: probe.directoryEstimatesAreRecursive
        )
        defer { progress.finishDiscovery() }
        let stream = AsyncStream<WalkEvent>.makeStream()
        // External media start with a moderate look-ahead and initial parallelism;
        // the walk controller backs off on I/O errors and recovers when stable.
        let external = items.contains { Self.isExternalVolume($0) }
        let backlog = TransferSemaphore(permits: external ? Self.externalMaxLookaheadEvents : Self.maxLookaheadEvents)
        let control = WalkControl()
        let producer = Task.detached(priority: .userInitiated) {
            await Self.produceWalk(
                probe: probe, destination: destination, operation: operation,
                topLevelName: topLevelName, progress: progress,
                continuation: stream.continuation, backlog: backlog, token: token, control: control)
            stream.continuation.finish()
        }
        try await consumeWalk(
            stream: stream.stream, destination: destination, operation: operation,
            progress: progress, backlog: backlog, token: token, control: control,
            initialConcurrency: external ? Self.externalInitialConcurrency : Self.walkConcurrency,
            maxConcurrency: Self.walkConcurrency)
        await producer.value
    }

    /// Sync helper: direct children only — recursion is the producer's job.
    /// (FileManager.enumerator(at:) is recursive and caused duplicate flat copies.)
    nonisolated static func collectEntries(_ dir: URL) -> [(url: URL, size: Int64, isDirectory: Bool)] {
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

    // MARK: - One File, Detached

    /// Returns the shared IOResult so failures keep full diagnostics.
    /// Directories (packages) always go through performIO — FileManager copies
    /// them whole; only regular large files use the streaming path.
    nonisolated static func copyOneDetached(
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
