// SFTPTransferConcurrency.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Bounded parallelism for recursive SFTP transfers. A single
//   semaphore is shared across the whole recursion so concurrent FILE
//   transfers never exceed the limit regardless of tree depth. Set the
//   permit count to 1 to restore fully sequential behavior.

import Foundation

// MARK: - Transfer Semaphore

/// Async counting semaphore with direct permit handoff to waiters.
final class TransferSemaphore: @unchecked Sendable {
    private let lock = NSLock()
    private var available: Int
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(permits: Int) {
        available = max(1, permits)
    }

    // MARK: - Acquire

    func acquire() async {
        await withCheckedContinuation { continuation in
            lock.lock()
            if available > 0 {
                available -= 1
                lock.unlock()
                continuation.resume()
            } else {
                waiters.append(continuation)
                lock.unlock()
            }
        }
    }

    // MARK: - Release

    func release() {
        lock.lock()
        if !waiters.isEmpty {
            // Hand the permit directly to the longest-waiting task.
            let waiter = waiters.removeFirst()
            lock.unlock()
            waiter.resume()
        } else {
            available += 1
            lock.unlock()
        }
    }
}

// MARK: - Upload Progress Counter

/// Thread-safe completed-file counter for parallel upload progress fractions.
final class UploadProgressCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var completed = 0
    let total: Int

    init(total: Int) {
        self.total = max(1, total)
    }

    // MARK: - Fraction

    /// Combined fraction: finished files plus the current file's own fraction.
    func fraction(adding fileFraction: Double) -> Double {
        lock.lock()
        let done = completed
        lock.unlock()
        return min(1, (Double(done) + fileFraction) / Double(total))
    }

    func markCompleted() {
        lock.lock()
        completed += 1
        lock.unlock()
    }
}

// MARK: - Concurrency Limit

enum SFTPTransferConcurrency {
    /// Concurrent file transfers per recursive operation. Latency-bound
    /// links benefit up to this bound; raise cautiously — each transfer
    /// holds an SFTP handle on the shared client.
    static let maxConcurrentFileTransfers = 4
}
