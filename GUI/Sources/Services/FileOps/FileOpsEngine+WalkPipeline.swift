// FileOpsEngine+WalkPipeline.swift
// MiMiNavigator
//
// Description: Look-ahead walk pipeline for single-pass copy/move. A detached
//   producer walks the source tree and yields events into a bounded stream
//   (TransferSemaphore permits cap the RAM backlog), so discovered totals lead
//   the copy front and the progress bar reflects real work instead of pinning
//   near 100%. The MainActor consumer resolves conflicts serially and dispatches
//   bounded-parallel copies; move removals stay post-order via a tracker.

import Foundation

// MARK: - Walk Event
enum WalkEvent: Sendable {
    case ensureDirectory(URL)
    case file(source: URL, targetDir: URL, size: Int64)
    case directoryDone(source: URL, parent: URL?)
}

// MARK: - Walk Outcome
struct WalkOutcome: Sendable {
    let source: URL
    let target: URL
    let result: FileOpsEngine.IOResult
}

// MARK: - Walk Control
/// Shared stop flag so a consumer-side abort (error, conflict stop) halts the
/// producer promptly instead of walking the whole tree.
final class WalkControl: @unchecked Sendable {
    private let lock = NSLock()
    private var stopped = false
    var isStopped: Bool {
        lock.lock()
        defer { lock.unlock() }
        return stopped
    }
    func stop() {
        lock.lock()
        stopped = true
        lock.unlock()
    }
}

// MARK: - Walk Visit Guard
/// Directory identity by (device, inode). Corrupted volumes (damaged NTFS
/// indexes) present phantom trees: the same directory appears under many
/// paths or loops back to an ancestor, which makes a naive walk endless.
struct DirIdentity: Hashable {
    let dev: UInt64
    let inode: UInt64
}

/// Tracks directories already visited during one walk. A repeat, or excessive
/// depth, means a phantom/cyclic structure — the subtree is skipped so the
/// walk stays finite and the copy front keeps moving.
final class WalkVisitGuard {
    private var seen: Set<DirIdentity> = []
    func checkAndMark(_ dir: URL, depth: Int, maxDepth: Int) -> Bool {
        if depth > maxDepth { return false }
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: dir.path),
              let dev = (attrs[.systemNumber] as? NSNumber)?.uint64Value,
              let inode = (attrs[.systemFileNumber] as? NSNumber)?.uint64Value else { return true }
        let id = DirIdentity(dev: dev, inode: inode)
        if seen.contains(id) { return false }
        seen.insert(id)
        return true
    }
}

// MARK: - Concurrency Controller
/// AIMD-style adaptive copy parallelism: halve on I/O failure, raise by one
/// after a window of stable successes, bounded by [1, maxConcurrency]. The walk
/// starts fast and backs off only when the volume actually struggles, then
/// recovers on its own — degraded media no longer stalls the whole operation.
@MainActor
final class WalkConcurrencyController {
    private(set) var current: Int
    private let maxConcurrency: Int
    private let raiseWindow: Int
    private var successesSinceRaise = 0
    init(initial: Int, maxConcurrency: Int, raiseWindow: Int = 64) {
        current = Swift.max(1, min(initial, maxConcurrency))
        self.maxConcurrency = Swift.max(1, maxConcurrency)
        self.raiseWindow = Swift.max(1, raiseWindow)
    }
    var limit: Int { current }
    func note(succeeded: Bool) {
        guard succeeded else {
            successesSinceRaise = 0
            let reduced = Swift.max(1, current / 2)
            if reduced != current {
                log.info("[FileOps] walk: I/O error — concurrency \(current) → \(reduced)")
                current = reduced
            }
            return
        }
        successesSinceRaise += 1
        guard successesSinceRaise >= raiseWindow, current < maxConcurrency else { return }
        current += 1
        successesSinceRaise = 0
        log.info("[FileOps] walk: stable — concurrency raised to \(current)")
    }
}

// MARK: - Removal Tracker
/// MainActor-only bookkeeping for post-order source removal during move:
/// in-flight direct files per directory plus subdirectories awaiting removal.
@MainActor
final class WalkRemovalTracker {
    var outstanding: [URL: Int] = [:]
    var pending: Set<URL> = []
    var parent: [URL: URL] = [:]
}

// MARK: - Walk Pipeline

extension FileOpsEngine {

    /// Maximum discovered-not-yet-processed events buffered in RAM.
    static let maxLookaheadEvents = 4096
    static let externalMaxLookaheadEvents = 1024
    static let walkConcurrency = 8
    static let externalInitialConcurrency = 4
    nonisolated(unsafe) private static let maxWalkDepth = 128
    private static let freeSpaceCheckBytes: Int64 = 256 * 1024 * 1024
    private static let freeSpaceMargin: Int64 = 32 * 1024 * 1024

    // MARK: - Producer (detached)

    nonisolated static func produceWalk(
        probe: ProbeResult,
        destination: URL,
        operation: FileOpType,
        topLevelName: String?,
        progress: FileOpProgress,
        continuation: AsyncStream<WalkEvent>.Continuation,
        backlog: TransferSemaphore,
        token: CancelToken,
        control: WalkControl
    ) async {
        let visitGuard = WalkVisitGuard()
        for entry in probe.entries {
            if token.isCancelled || control.isStopped { return }
            if entry.isDirectory {
                let name = topLevelName ?? entry.url.lastPathComponent
                await produceDir(
                    source: entry.url, targetDir: destination.appendingPathComponent(name),
                    parentSource: nil, operation: operation, progress: progress,
                    continuation: continuation, backlog: backlog, token: token, control: control,
                    visitGuard: visitGuard, depth: 0)
            } else {
                await backlog.acquire()
                if token.isCancelled || control.isStopped { backlog.release(); return }
                continuation.yield(.file(source: entry.url, targetDir: destination, size: entry.size))
            }
        }
    }

    private nonisolated static func produceDir(
        source: URL,
        targetDir: URL,
        parentSource: URL?,
        operation: FileOpType,
        progress: FileOpProgress,
        continuation: AsyncStream<WalkEvent>.Continuation,
        backlog: TransferSemaphore,
        token: CancelToken,
        control: WalkControl,
        visitGuard: WalkVisitGuard,
        depth: Int
    ) async {
        if token.isCancelled || control.isStopped { return }
        // Corrupted volumes present phantom directory trees: the same directory
        // appearing under many paths, or loops, or excessive depth. Skipping
        // them keeps the walk finite instead of hanging on a damaged volume.
        guard visitGuard.checkAndMark(source, depth: depth, maxDepth: Self.maxWalkDepth) else {
            log.warning("[FileOps] walk: skipping phantom/cyclic directory depth=\(depth) path='\(source.path)'")
            return
        }
        await backlog.acquire()
        if token.isCancelled || control.isStopped { backlog.release(); return }
        continuation.yield(.ensureDirectory(targetDir))
        let entries = collectEntries(source)
        let files = entries.filter { !$0.isDirectory }
        let dirs = entries.filter { $0.isDirectory }
        if !files.isEmpty {
            let bytes = files.reduce(Int64(0)) { $0 + $1.size }
            await MainActor.run { progress.addDiscovered(files: files.count, bytes: bytes) }
        }
        for file in files {
            if token.isCancelled || control.isStopped { return }
            await backlog.acquire()
            if token.isCancelled || control.isStopped { backlog.release(); return }
            continuation.yield(.file(source: file.url, targetDir: targetDir, size: file.size))
        }
        for dir in dirs {
            await produceDir(
                source: dir.url, targetDir: targetDir.appendingPathComponent(dir.url.lastPathComponent),
                parentSource: source, operation: operation, progress: progress,
                continuation: continuation, backlog: backlog, token: token, control: control,
                visitGuard: visitGuard, depth: depth + 1)
            if token.isCancelled || control.isStopped { return }
        }
        if operation == .move {
            await backlog.acquire()
            if token.isCancelled || control.isStopped { backlog.release(); return }
            continuation.yield(.directoryDone(source: source, parent: parentSource))
        }
    }

    // MARK: - Consumer (MainActor)

    func consumeWalk(
        stream: AsyncStream<WalkEvent>,
        destination: URL,
        operation: FileOpType,
        progress: FileOpProgress,
        backlog: TransferSemaphore,
        token: CancelToken,
        control: WalkControl,
        initialConcurrency: Int,
        maxConcurrency: Int
    ) async throws {
        var memorized: ConflictResolution? = nil
        var bytesSinceSpaceCheck: Int64 = 0
        var stop = false
        let tracker = WalkRemovalTracker()
        try await withThrowingTaskGroup(of: WalkOutcome.self) { group in
            var running = 0
            let controller = WalkConcurrencyController(initial: initialConcurrency, maxConcurrency: maxConcurrency)
            do {
                for await event in stream {
                    backlog.release()
                    if token.isCancelled || stop { continue }
                    switch event {
                    case .ensureDirectory(let dir):
                        await Task.detached(priority: .userInitiated) {
                            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                        }.value
                    case .file(let source, let targetDir, let size):
                        let prospective = targetDir.appendingPathComponent(source.lastPathComponent)
                        var target = prospective
                        if FileManager.default.fileExists(atPath: prospective.path) {
                            let remaining = max(0, progress.totalFiles - progress.processedFiles)
                            let resolution: (target: URL, skip: Bool, stop: Bool)
                            do {
                                resolution = try await resolveConflictIfNeeded(
                                    source: source, destination: targetDir, operation: operation,
                                    remaining: remaining, progress: progress, memorized: &memorized)
                            } catch {
                                // One unresolvable conflict must not abort the whole batch.
                                recordFailure(
                                    FileOperationDiagnostics.make(
                                        operation: operation, source: source, target: prospective, error: error),
                                    progress: progress)
                                continue
                            }
                            if resolution.stop { stop = true; control.stop(); continue }
                            if resolution.skip {
                                progress.fileSkipped(name: source.lastPathComponent)
                                continue
                            }
                            target = resolution.target
                        }
                        if running >= controller.limit {
                            if let done = try await group.next() {
                                await applyWalkOutcome(
                                    done, operation: operation, progress: progress,
                                    token: token, tracker: tracker)
                                controller.note(succeeded: done.result.succeeded)
                                running -= 1
                            }
                        }
                        progress.setCurrentFile(source.path)
                        tracker.outstanding[source.deletingLastPathComponent(), default: 0] += 1
                        group.addTask(priority: .userInitiated) {
                            let result = await Self.copyOneDetached(
                                source: source, target: target, size: size,
                                operation: operation, token: token, progress: progress)
                            return WalkOutcome(source: source, target: target, result: result)
                        }
                        running += 1
                        bytesSinceSpaceCheck += size
                        if bytesSinceSpaceCheck >= Self.freeSpaceCheckBytes {
                            bytesSinceSpaceCheck = 0
                            if let free = await availableSpace(at: destination), free < Self.freeSpaceMargin {
                                recordFailure(
                                    FileOperationDiagnostics.make(
                                        operation: operation, source: destination, target: destination,
                                        error: FileOpError.failed("Insufficient free space on destination")),
                                    progress: progress)
                                stop = true
                                control.stop()
                            }
                        }
                    case .directoryDone(let source, let parent):
                        guard operation == .move else { continue }
                        if tracker.outstanding[source, default: 0] == 0 {
                            await Task.detached(priority: .utility) {
                                try? FileManager.default.removeItem(at: source)
                            }.value
                        } else {
                            tracker.pending.insert(source)
                            if let parent {
                                tracker.parent[source] = parent
                                tracker.outstanding[parent, default: 0] += 1
                            }
                        }
                    }
                }
            } catch {
                control.stop()
                for await _ in stream { backlog.release() }
                try? await group.waitForAll()
                throw error
            }
            while let done = try await group.next() {
                await applyWalkOutcome(
                    done, operation: operation, progress: progress, token: token, tracker: tracker)
                controller.note(succeeded: done.result.succeeded)
            }
        }
    }

    // MARK: - Outcome Application

    private func applyWalkOutcome(
        _ outcome: WalkOutcome,
        operation: FileOpType,
        progress: FileOpProgress,
        token: CancelToken,
        tracker: WalkRemovalTracker
    ) async {
        let dir = outcome.source.deletingLastPathComponent()
        tracker.outstanding[dir, default: 0] -= 1
        guard !token.isCancelled else { return }
        if outcome.result.succeeded {
            if operation == .copy { progress.recordCompletedTransfer(from: outcome.source, to: outcome.target) }
            if operation == .move { try? FileManager.default.removeItem(at: outcome.source) }
            progress.fileCompleted(name: outcome.source.lastPathComponent, success: true)
            progress.add(bytes: outcome.result.bytes)
        } else if let diagnostic = outcome.result.diagnostic {
            recordFailure(diagnostic, progress: progress)
        }
        guard operation == .move else { return }
        await removeDrainedDirs(startingAt: dir, tracker: tracker)
    }

    /// Removes source directories whose copies all finished, cascading
    /// post-order upward through parents that are pending removal.
    private func removeDrainedDirs(startingAt dir: URL, tracker: WalkRemovalTracker) async {
        var current: URL? = dir
        while let d = current {
            guard tracker.outstanding[d, default: 0] == 0, tracker.pending.contains(d) else { break }
            tracker.pending.remove(d)
            await Task.detached(priority: .utility) { try? FileManager.default.removeItem(at: d) }.value
            let parent = tracker.parent[d]
            tracker.parent.removeValue(forKey: d)
            if let parent { tracker.outstanding[parent, default: 0] -= 1 }
            current = parent
        }
    }
}
