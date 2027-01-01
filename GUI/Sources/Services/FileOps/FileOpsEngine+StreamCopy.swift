// FileOpsEngine+StreamCopy.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 14.05.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Fast stream copy for large files — FileHandle I/O, APFS clone fast path,
//   read-ahead double buffering (prefetch of chunk N+1 overlaps the write of chunk N),
//   throttled byte progress and mid-file cancellation with partial-file cleanup.
//   Only large files (> largeFileThreshold) reach this path; small files use performIO.

import Darwin
import Foundation

// MARK: - Stream Copy

extension FileOpsEngine {

    func streamCopy(
        from source: URL,
        to destination: URL,
        progress: FileOpProgress,
        isCancelled: (@Sendable () -> Bool)? = nil
    ) async throws {
        let bytesChannel = AsyncStream<Int64>.makeStream()
        let token = progress.cancelToken
        let cancelChecker = isCancelled ?? { token.isCancelled }
        let copyTask = Task.detached(priority: .userInitiated) {
            Self.performStreamCopy(from: source, to: destination, isCancelled: cancelChecker, onChunk: { bytes in
                bytesChannel.continuation.yield(bytes)
            })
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
            return
        case .failure(let error):
            if case .cancelled = error {
                // Remove the partial destination so no corrupt leftover remains.
                try? FileManager.default.removeItem(at: destination)
                progress.cancelToken.cancel()
            }
            throw error
        }
    }

    // MARK: - Perform Stream Copy

    nonisolated static func performStreamCopy(
        from source: URL,
        to destination: URL,
        isCancelled: (@Sendable () -> Bool)? = nil,
        onChunk: @Sendable (Int64) -> Void = { _ in }
    ) -> Result<Void, FileOpError> {
        // Fast path: APFS copy-on-write clone — instant for same-volume copies.
        if tryClonefile(source: source, to: destination) {
            clearExternalSourceFlags(source: source, target: destination)
            if let size = try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                onChunk(Int64(size))
            }
            return .success(())
        }
        guard let input = try? FileHandle(forReadingFrom: source) else { return .failure(.fileNotFound(source.path)) }
        let fm = FileManager.default
        if !fm.fileExists(atPath: destination.path) {
            guard fm.createFile(atPath: destination.path, contents: nil) else {
                try? input.close()
                return .failure(.invalidDest(destination.path))
            }
        }
        guard let output = FileHandle(forWritingAtPath: destination.path) else {
            try? input.close()
            return .failure(.invalidDest(destination.path))
        }
        defer { try? input.close(); try? output.close() }
        do {
            try output.truncate(atOffset: 0)
        } catch {
            return .failure(.writeFailed(destination.path))
        }
        let bufSize = 4 * 1024 * 1024
        let readQueue = DispatchQueue(label: "MiMiNavigator.copy-read", qos: .userInitiated)
        var pending: Int64 = 0
        var lastReport = Date()
        // Watchdog: a degraded or disconnected volume can block a read forever.
        // Every wait on the read queue is bounded so the operation fails with a
        // clear error instead of hanging; an abandoned read thread dies with the
        // volume while the copy front reports the failure and moves on.
        let readWatchdog = DispatchTimeInterval.seconds(30)
        let readChunk: () -> Result<Data, FileOpError> = {
            let box = ReadAheadBox()
            let semaphore = DispatchSemaphore(value: 0)
            readQueue.async {
                do {
                    let data = try input.read(upToCount: bufSize) ?? Data()
                    box.store(.success(data))
                } catch {
                    box.store(.failure(error))
                }
                semaphore.signal()
            }
            if semaphore.wait(timeout: .now() + readWatchdog) == .timedOut {
                return .failure(.volumeNotResponding(source.path))
            }
            guard let result = box.fetch() else { return .failure(.readFailed(source.path)) }
            switch result {
            case .success(let data): return .success(data)
            case .failure: return .failure(.readFailed(source.path))
            }
        }
        var current: Data
        switch readChunk() {
        case .success(let data): current = data
        case .failure(let error): return .failure(error)
        }
        // Double buffering: the read of chunk N+1 runs on readQueue while chunk N is written here.
        while !current.isEmpty {
            if isCancelled?() == true { return .failure(.cancelled) }
            let box = ReadAheadBox()
            let semaphore = DispatchSemaphore(value: 0)
            readQueue.async {
                do {
                    let next = try input.read(upToCount: bufSize) ?? Data()
                    box.store(.success(next))
                } catch {
                    box.store(.failure(error))
                }
                semaphore.signal()
            }
            do {
                try output.write(contentsOf: current)
            } catch {
                // Drain the in-flight prefetch read so the defer never closes the
                // input handle while the read queue is still using it.
                _ = semaphore.wait(timeout: .now() + readWatchdog)
                return .failure(.writeFailed(destination.path))
            }
            pending += Int64(current.count)
            let now = Date()
            // Throttle progress reports: ~32 MB or 0.25 s, not per chunk.
            if pending >= 32 * 1024 * 1024 || now.timeIntervalSince(lastReport) >= 0.25 {
                onChunk(pending)
                pending = 0
                lastReport = now
            }
            if semaphore.wait(timeout: .now() + readWatchdog) == .timedOut {
                return .failure(.volumeNotResponding(source.path))
            }
            if isCancelled?() == true { return .failure(.cancelled) }
            // Nil is unreachable: the read closure always stores before signaling.
            guard let result = box.fetch() else { return .failure(.readFailed(source.path)) }
            switch result {
            case .success(let next):
                current = next
            case .failure:
                return .failure(.readFailed(source.path))
            }
        }
        if pending > 0 { onChunk(pending) }
        clearExternalSourceFlags(source: source, target: destination)
        return .success(())
    }

    // MARK: - APFS Clone Fast Path

    private typealias ClonefileFunction = @convention(c) (UnsafePointer<CChar>, UnsafePointer<CChar>, Int32) -> Int32

    nonisolated(unsafe) private static let clonefileSymbol: UnsafeMutableRawPointer? = {
        // RTLD_DEFAULT ((void *) -2) is a C macro Swift cannot import — use the raw value.
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), "clonefile")
    }()

    /// Instant copy-on-write clone when source and destination share an APFS volume.
    /// Returns false on any failure (cross-volume, non-APFS, existing destination) — caller falls back to streaming.
    nonisolated static func tryClonefile(source: URL, to destination: URL) -> Bool {
        guard let symbol = clonefileSymbol else { return false }
        guard FileManager.default.fileExists(atPath: source.path),
              !FileManager.default.fileExists(atPath: destination.path) else { return false }
        let fn = unsafeBitCast(symbol, to: ClonefileFunction.self)
        let result = source.path.withCString { src in
            destination.path.withCString { dst in fn(src, dst, 0) }
        }
        return result == 0
    }
}

// MARK: - Read-Ahead Box

/// Thread-safe handoff slot for one prefetched chunk: the read queue stores the read
/// outcome, the copying thread fetches it after the semaphore wait.
/// @unchecked Sendable — the mutable payload is only touched while holding the lock.
private final class ReadAheadBox: @unchecked Sendable {
    private let lock = NSLock()
    private var payload: Result<Data, Error>?

    // MARK: - Store Read Outcome
    func store(_ result: Result<Data, Error>) {
        lock.lock()
        payload = result
        lock.unlock()
    }

    // MARK: - Fetch Read Outcome
    func fetch() -> Result<Data, Error>? {
        lock.lock()
        defer { lock.unlock() }
        return payload
    }
}
