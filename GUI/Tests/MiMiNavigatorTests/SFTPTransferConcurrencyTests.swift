// SFTPTransferConcurrencyTests.swift
// MiMiNavigatorTests
//
// Description: Tests for the bounded-parallelism primitives used by recursive
//   SFTP transfers — semaphore permit bound, permit handoff, progress fractions.

import Foundation
import XCTest
@testable import MiMiNavigator

// MARK: - Locked Counter Box

private final class LockedCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = 0
    private var peak = 0

    func increment() -> Int {
        lock.lock()
        defer { lock.unlock() }
        storage += 1
        peak = max(peak, storage)
        return storage
    }

    func decrement() {
        lock.lock()
        storage -= 1
        lock.unlock()
    }

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    var peakValue: Int {
        lock.lock()
        defer { lock.unlock() }
        return peak
    }
}

// MARK: - SFTP Transfer Concurrency Tests

@MainActor
final class SFTPTransferConcurrencyTests: XCTestCase {

    // MARK: - Semaphore Bound

    func testSemaphoreNeverExceedsPermits() async {
        let semaphore = TransferSemaphore(permits: 2)
        let active = LockedCounter()
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<10 {
                group.addTask {
                    await semaphore.acquire()
                    _ = active.increment()
                    try? await Task.sleep(for: .milliseconds(20))
                    active.decrement()
                    semaphore.release()
                }
            }
            await group.waitForAll()
        }
        XCTAssertEqual(active.peakValue, 2, "Concurrent holders must never exceed permits")
        XCTAssertEqual(active.value, 0, "All holders must release")
    }

    // MARK: - Permit Handoff

    func testSemaphoreHandsPermitToWaiter() async {
        let semaphore = TransferSemaphore(permits: 1)
        await semaphore.acquire()
        let acquired = LockedCounter()
        let waiter = Task {
            await semaphore.acquire()
            _ = acquired.increment()
            semaphore.release()
        }
        try? await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(acquired.value, 0, "Waiter must block while the permit is held")
        semaphore.release()
        await waiter.value
        XCTAssertEqual(acquired.value, 1, "Waiter must proceed after release")
    }

    func testSemaphoreReusedAcrossWaves() async {
        let semaphore = TransferSemaphore(permits: 3)
        for _ in 0..<3 {
            await withTaskGroup(of: Void.self) { group in
                for _ in 0..<6 {
                    group.addTask {
                        await semaphore.acquire()
                        semaphore.release()
                    }
                }
                await group.waitForAll()
            }
        }
        // If permits leaked, later waves would hang — reaching here proves reuse.
        XCTAssertTrue(true)
    }

    // MARK: - Progress Counter

    func testProgressCounterFractions() {
        let counter = UploadProgressCounter(total: 4)
        XCTAssertEqual(counter.fraction(adding: 0), 0, accuracy: 0.001)
        XCTAssertEqual(counter.fraction(adding: 0.5), 0.125, accuracy: 0.001)
        counter.markCompleted()
        XCTAssertEqual(counter.fraction(adding: 0), 0.25, accuracy: 0.001)
        XCTAssertEqual(counter.fraction(adding: 1), 0.5, accuracy: 0.001)
        counter.markCompleted()
        counter.markCompleted()
        counter.markCompleted()
        XCTAssertEqual(counter.fraction(adding: 1), 1, accuracy: 0.001, "Fractions cap at 1")
        XCTAssertEqual(counter.fraction(adding: 5), 1, accuracy: 0.001, "Overflow caps at 1")
    }

    func testProgressCounterEmptyDirectory() {
        let counter = UploadProgressCounter(total: 0)
        XCTAssertEqual(counter.fraction(adding: 0.5), 0.5, accuracy: 0.001, "Total clamps to 1")
    }
}
