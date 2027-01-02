// DirectorySizeRefreshPolicyTests.swift
// MiMiNavigatorTests
//
// Description: Regression tests for the event-aware directory size refresh cadence.

import FileModelKit
import Foundation
import XCTest
@testable import MiMiNavigator

// MARK: - Directory Size Refresh Policy Tests
final class DirectorySizeRefreshPolicyTests: XCTestCase {

    // MARK: - Unknown Size Determined Immediately
    func testEventInvalidationDoesNotThrottleNeverScannedDirectory() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DirectorySizeRefreshPolicyTests-\(UUID().uuidString)", isDirectory: true)
        let parent = root.appendingPathComponent("parent", isDirectory: true)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data(repeating: 1, count: 5).write(to: parent.appendingPathComponent("small.bin"))
        let service = DirectorySizeService.shared
        await service.releaseMemoryCache()
        await service.removePersistentCache(affectedBy: [root, parent])
        await service.invalidateCache(affectedBy: [parent])
        let result = await service.requestSizeResult(for: parent)
        XCTAssertEqual(result.status, "exact", "unknown size must be determined immediately, not held on a dash")
        XCTAssertEqual(result.size, 5)
        await service.removePersistentCache(affectedBy: [root, parent])
    }

    // MARK: - Isolated Event Keeps Idle Cadence
    func testIsolatedEventKeepsIdleRefreshInterval() async {
        let service = DirectorySizeService.shared
        await service.releaseMemoryCache()
        let path = "/tmp/\(UUID().uuidString)"
        await service.noteEventActivity(for: [path])
        let scheduleInterval = await service.refreshScheduleInterval(for: [path])
        XCTAssertEqual(scheduleInterval, DirectorySizeService.refreshThrottleInterval)
        let resolved = await service.resolveURLForSizing(URL(fileURLWithPath: path)).path
        let now = Date().timeIntervalSince1970
        let effective = await service.effectiveRefreshInterval(forPath: resolved, now: now)
        XCTAssertEqual(effective, DirectorySizeService.refreshThrottleInterval)
    }

    // MARK: - Frequent Events Activate Fast Cadence
    func testFrequentEventsActivateActiveRefreshInterval() async {
        let service = DirectorySizeService.shared
        await service.releaseMemoryCache()
        let path = "/tmp/\(UUID().uuidString)"
        await service.noteEventActivity(for: [path])
        await service.noteEventActivity(for: [path])
        let scheduleInterval = await service.refreshScheduleInterval(for: [path])
        XCTAssertEqual(scheduleInterval, DirectorySizeService.activeRefreshInterval)
        let resolved = await service.resolveURLForSizing(URL(fileURLWithPath: path)).path
        let now = Date().timeIntervalSince1970
        let effective = await service.effectiveRefreshInterval(forPath: resolved, now: now)
        XCTAssertEqual(effective, DirectorySizeService.activeRefreshInterval)
        let afterBurst = await service.effectiveRefreshInterval(forPath: resolved, now: now + DirectorySizeService.activeRefreshInterval + 1)
        XCTAssertEqual(afterBurst, DirectorySizeService.refreshThrottleInterval, "cadence must revert to idle after events stop")
    }

    // MARK: - Mid-Flight Invalidation Downgrades To Approximate
    func testInvalidatedInflightScanReturnsApproximateResult() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DirectorySizeRefreshPolicyTests-\(UUID().uuidString)", isDirectory: true)
        let parent = root.appendingPathComponent("parent", isDirectory: true)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data(repeating: 1, count: 5).write(to: parent.appendingPathComponent("small.bin"))
        let service = DirectorySizeService.shared
        await service.releaseMemoryCache()
        await service.removePersistentCache(affectedBy: [root, parent])
        let key = await service.resolveURLForSizing(parent).path
        let placeholder = Task<DirectorySizeScanResult, Never> { .exact(5) }
        await service.setInFlightTask(placeholder, for: key)
        await service.invalidateCache(affectedBy: [parent])
        let result = await service.finishScan(
            for: parent,
            result: .exact(5),
            cancellation: DirectorySizeCancellationState()
        )
        XCTAssertEqual(result.status, "approximate", "scan invalidated mid-flight must not be served as exact")
        XCTAssertEqual(result.size, 5)
        let validated = await service.cachedSizeIfAvailable(for: parent)
        XCTAssertNil(validated, "approximate result must not validate the cache entry")
        let entry = await service.cacheEntry(for: parent)
        XCTAssertEqual(entry?.size, 5, "approximate value stays visible as a stale cache entry")
        await service.clearInFlightTask(for: key)
        await service.removePersistentCache(affectedBy: [root, parent])
    }
}
