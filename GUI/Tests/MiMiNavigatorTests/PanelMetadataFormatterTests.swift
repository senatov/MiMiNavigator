// PanelMetadataFormatterTests.swift
// MiMiNavigatorTests
//
// Description: Regression tests for panel metadata and keyboard interaction policy.

import FileModelKit
import Foundation
import XCTest
@testable import MiMiNavigator

// MARK: - Panel Metadata Formatter Tests

@MainActor
final class PanelMetadataFormatterTests: XCTestCase {

    func testSystemDateFormatIncludesFullYear() {
        let date = Date(timeIntervalSince1970: 0) // 01.01.1970 UTC
        let formatted = PanelMetadataFormatter.date(date, format: "system")
        XCTAssertTrue(formatted.contains("1970"), "System format must show the full year, got: \(formatted)")
        // Fixed numeric shape dd.MM.yyyy HH:mm — no month names, no AM/PM, any timezone.
        let numericPattern = #"^\d{2}\.\d{2}\.\d{4} \d{2}:\d{2}$"#
        XCTAssertNotNil(formatted.range(of: numericPattern, options: .regularExpression),
                        "System format must be numeric dd.MM.yyyy HH:mm, got: \(formatted)")
    }

    func testLongDateFormatIncludesFullYear() {
        let date = Date(timeIntervalSince1970: 0)
        let formatted = PanelMetadataFormatter.date(date, format: "long")
        XCTAssertTrue(formatted.contains("1970"), "Long format must show the full year, got: \(formatted)")
    }

    func testISODateFormatIncludesFullYear() {
        let date = Date(timeIntervalSince1970: 0)
        let formatted = PanelMetadataFormatter.date(date, format: "iso")
        XCTAssertTrue(formatted.hasPrefix("1970-01-01"), "ISO format must start with the full year, got: \(formatted)")
    }

    func testUnknownFormatFallsBackToFullYear() {
        let date = Date(timeIntervalSince1970: 0)
        let formatted = PanelMetadataFormatter.date(date, format: "nonexistent-style")
        XCTAssertTrue(formatted.contains("1970"), "Fallback format must show the full year, got: \(formatted)")
        let numericPattern = #"^\d{2}\.\d{2}\.\d{4} \d{2}:\d{2}$"#
        XCTAssertNotNil(formatted.range(of: numericPattern, options: .regularExpression),
                        "Fallback must be numeric dd.MM.yyyy HH:mm, got: \(formatted)")
    }

    func testSecondsFormatIncludesSeconds() {
        let date = Date(timeIntervalSince1970: 0)
        let formatted = PanelMetadataFormatter.date(date, format: "seconds")
        let pattern = #"^\d{2}\.\d{2}\.\d{4} \d{2}:\d{2}:\d{2}$"#
        XCTAssertNotNil(formatted.range(of: pattern, options: .regularExpression),
                        "Seconds format must be dd.MM.yyyy HH:mm:ss, got: \(formatted)")
    }

    func testDateOnlyFormatHasNoTime() {
        let date = Date(timeIntervalSince1970: 0)
        let formatted = PanelMetadataFormatter.date(date, format: "dateOnly")
        let pattern = #"^\d{2}\.\d{2}\.\d{4}$"#
        XCTAssertNotNil(formatted.range(of: pattern, options: .regularExpression),
                        "Date-only format must be dd.MM.yyyy, got: \(formatted)")
    }

    func testShortFormatUsesTwoDigitYear() {
        let date = Date(timeIntervalSince1970: 0)
        let formatted = PanelMetadataFormatter.date(date, format: "short")
        let pattern = #"^\d{2}\.\d{2}\.\d{2} \d{2}:\d{2}$"#
        XCTAssertNotNil(formatted.range(of: pattern, options: .regularExpression),
                        "Short format must be dd.MM.yy HH:mm, got: \(formatted)")
    }

    func testRemovedMediumFormatFallsBackToNumeric() {
        // "medium" was removed from the picker (locale month names); a saved
        // preference with that value must degrade to the numeric system format.
        let date = Date(timeIntervalSince1970: 0)
        let formatted = PanelMetadataFormatter.date(date, format: "medium")
        let pattern = #"^\d{2}\.\d{2}\.\d{4} \d{2}:\d{2}$"#
        XCTAssertNotNil(formatted.range(of: pattern, options: .regularExpression),
                        "Removed medium format must fall back to numeric, got: \(formatted)")
    }

    func testShallowDirectorySizeIsApproximateAndExactSizeIsNot() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = CustomFile(path: directory.path)
        file.cachedShallowSize = 3_221_225_472
        let shallow = PanelMetadataFormatter.size(for: file, format: "binary")
        XCTAssertTrue(shallow.hasPrefix("~"), "Shallow estimate must be visibly approximate: \(shallow)")
        file.cachedDirectorySize = 4_000_000_000
        let stale = PanelMetadataFormatter.size(for: file, format: "binary")
        XCTAssertTrue(stale.hasPrefix("~"), "Stale recursive size must remain visibly approximate: \(stale)")
        file.sizeIsExact = true
        let exact = PanelMetadataFormatter.size(for: file, format: "binary")
        XCTAssertFalse(exact.hasPrefix("~"), "Exact size must not carry the estimate marker: \(exact)")
    }
}

// MARK: - Panel Keyboard Policy Tests

@MainActor
final class PanelKeyboardPolicyTests: XCTestCase {
    func testNewFolderBypassesTextResponderRegardlessOfSelection() {
        XCTAssertFalse(DuoFilePanelKeyboardHandler.shouldPassToTextResponder(action: .newFolder, inlineRenameActive: false))
    }

    func testTextEditingStillWinsForOtherActionsAndInlineRename() {
        XCTAssertTrue(DuoFilePanelKeyboardHandler.shouldPassToTextResponder(action: .deleteFile, inlineRenameActive: false))
        XCTAssertTrue(DuoFilePanelKeyboardHandler.shouldPassToTextResponder(action: .newFolder, inlineRenameActive: true))
        XCTAssertTrue(DuoFilePanelKeyboardHandler.shouldPassToTextResponder(action: nil, inlineRenameActive: false))
    }
}

// MARK: - Mounted Volume Catalog Tests

final class MountedVolumeCatalogTests: XCTestCase {
    func testMountTableSnapshotReturnsQuickly() {
        let started = Date()
        let volumes = MountedVolumeCatalog.fetch()
        XCTAssertLessThan(Date().timeIntervalSince(started), 2.0)
        XCTAssertTrue(volumes.contains { $0.url.path == "/" })
        XCTAssertTrue(volumes.allSatisfy { $0.url.isFileURL })
    }

    func testMountedVolumeIdentityDoesNotResolveFilesystemPath() {
        let url = URL(fileURLWithPath: "/Volumes/volume 3", isDirectory: true)
        let item = FinderSidebarItem(title: "volume 3", systemImage: "externaldrive", action: .navigate(url))
        let started = Date()
        XCTAssertEqual(item.identityKey, url.path)
        XCTAssertLessThan(Date().timeIntervalSince(started), 2.0)
    }

    func testCapacityUsesSnapshotBytesAndFilesystem() {
        let volume = MountedVolumeInfo(
            url: URL(fileURLWithPath: "/Volumes/volume 3", isDirectory: true),
            name: "volume 3", filesystem: "ntfs", isInternal: false,
            isRemovable: true, isLocal: true, freeBytes: 1_024, totalBytes: 2_048
        )
        let details = VolumeStatusInfo.details(for: volume)
        XCTAssertTrue(details?.label.contains("NTFS") == true)
        XCTAssertEqual(details?.usedFraction, 0.5)
        XCTAssertEqual(details?.systemImage, "externaldrive.fill")
    }
}

// MARK: - Mounted Volume Size Policy Tests

final class MountedVolumeSizePolicyTests: XCTestCase {
    func testOnlyVolumeRootIsExcludedFromRecursiveSizing() {
        XCTAssertTrue(AppState.isMountedVolumeRootPath("/Volumes/Disk"))
        XCTAssertFalse(AppState.isMountedVolumeRootPath("/Volumes/Disk/2017.01.28"))
        XCTAssertFalse(AppState.isMountedVolumeRootPath("/tmp/2017.01.28"))
    }
}

// MARK: - Directory Size Cache Tests
@MainActor
final class DirectorySizeCacheTests: XCTestCase {
    // MARK: - Persistent Validation
    func testFullScanPersistsButHydratesAsStaleUntilValidated() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DirectorySizeCacheTests-\(UUID().uuidString)", isDirectory: true)
        let parent = root.appendingPathComponent("parent", isDirectory: true)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data(repeating: 1, count: 5).write(to: parent.appendingPathComponent("small.bin"))
        let service = DirectorySizeService.shared
        await service.releaseMemoryCache()
        await service.removePersistentCache(affectedBy: [parent])
        let initial = await service.requestSizeResult(for: parent)
        XCTAssertEqual(initial.size, 5)
        await service.releaseMemoryCache()
        let copyCached = await service.cachedSizeIfAvailable(for: parent)
        XCTAssertNil(copyCached)
        let hydrated = CustomFile(path: parent.path)
        _ = await service.hydrateCachedSizes(for: [hydrated])
        XCTAssertTrue(hydrated.cachedDirectorySize == 5 && !hydrated.sizeIsExact)
        XCTAssertTrue(PanelMetadataFormatter.size(for: hydrated, format: "binary").hasPrefix("~"))
        let known = KnownItemInfo(file: hydrated)
        XCTAssertTrue(known.directorySize == 5 && !known.directorySizeIsExact)
        _ = await service.requestSizeResult(for: parent)
        let exactCopyCache = await service.cachedSizeIfAvailable(for: parent)
        XCTAssertEqual(exactCopyCache, 5)
        await service.removePersistentCache(affectedBy: [parent])
    }

    // MARK: - Deep Change Throttling
    func testDeepChangeKeepsVisibleSizeAndThrottlesRefresh() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DirectorySizeCacheTests-\(UUID().uuidString)", isDirectory: true)
        let parent = root.appendingPathComponent("parent", isDirectory: true)
        let child = parent.appendingPathComponent("child", isDirectory: true)
        try FileManager.default.createDirectory(at: child, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data(repeating: 1, count: 5).write(to: child.appendingPathComponent("small.bin"))
        let service = DirectorySizeService.shared
        await service.releaseMemoryCache()
        await service.removePersistentCache(affectedBy: [parent])
        let initial = await service.requestSizeResult(for: parent)
        XCTAssertEqual(initial.size, 5)
        let appState = AppState()
        let scanner = try XCTUnwrap(appState.scanner)
        let row = CustomFile(path: parent.path)
        row.cachedChildCount = 1
        row.cachedDirectorySize = 5
        row.sizeIsExact = true
        appState.displayedRightFiles = [row]
        let initialRevision = appState.directorySizeRevisions.value(for: parent.path), initialSizeVersion = row.sizeVersion
        let attributes = try FileManager.default.attributesOfItem(atPath: parent.path)
        let modification = try XCTUnwrap(attributes[.modificationDate] as? Date)
        try Data(repeating: 2, count: 10).write(to: child.appendingPathComponent("deep.bin"))
        try FileManager.default.setAttributes([.modificationDate: modification], ofItemAtPath: parent.path)
        let patch = FSEventsDirectoryWatcher.DirectoryPatch(
            childCountUpdates: [Self.alternateFirmlinkPath(parent.path): 1],
            addedOrModified: [], removedPaths: [],
            watchedPath: Self.alternateFirmlinkPath(root.path), needsFullRescan: false
        )
        await scanner.invalidateDirectorySizes(for: patch)
        await scanner.applyChildCountUpdates(patch.childCountUpdates, to: [row])
        XCTAssertEqual(row.cachedDirectorySize, 5)
        XCTAssertFalse(row.sizeIsExact)
        XCTAssertEqual(row.sizeVersion, initialSizeVersion + 1)
        XCTAssertEqual(appState.directorySizeRevisions.value(for: parent.path), initialRevision)
        let throttled = await service.requestSizeResult(for: parent)
        XCTAssertEqual(throttled.status, "stale")
        XCTAssertEqual(throttled.size, 5)
        await scanner.invalidatePanelDirectorySizes(at: root.path, throttle: false)
        XCTAssertEqual(appState.directorySizeRevisions.value(for: parent.path), initialRevision + 1)
        let resized = await service.requestSizeResult(for: parent)
        XCTAssertEqual(resized.status, "exact")
        XCTAssertEqual(resized.size, 15)
        appState.displayedRightFiles = []
        await scanner.stopBatchFlushTimer()
        await service.removePersistentCache(affectedBy: [root, parent])
    }

    // MARK: - Batch Load Stability
    func testBatchLoadKeepsVisibleSizeAndUsesStaleResult() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DirectorySizeCacheTests-\(UUID().uuidString)", isDirectory: true)
        let parent = root.appendingPathComponent("parent", isDirectory: true)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data(repeating: 1, count: 5).write(to: parent.appendingPathComponent("small.bin"))
        let service = DirectorySizeService.shared
        await service.releaseMemoryCache()
        await service.removePersistentCache(affectedBy: [parent])
        _ = await service.requestSizeResult(for: parent)
        let appState = AppState()
        let scanner = try XCTUnwrap(appState.scanner)
        await scanner.beginBatchMutation()
        let row = CustomFile(path: parent.path)
        row.cachedChildCount = 1
        row.cachedDirectorySize = 5
        row.sizeIsExact = true
        appState.displayedRightFiles = [row]
        let initialRevision = appState.directorySizeRevisions.value(for: parent.path)
        let patch = FSEventsDirectoryWatcher.DirectoryPatch(
            childCountUpdates: [parent.path: 1], addedOrModified: [], removedPaths: [],
            watchedPath: root.path, needsFullRescan: false
        )
        await scanner.invalidateDirectorySizes(for: patch)
        await scanner.applyChildCountUpdates(patch.childCountUpdates, to: [row])
        let result = await service.requestSizeResult(for: parent)
        XCTAssertEqual(result.status, "stale")
        XCTAssertEqual(row.cachedDirectorySize, 5)
        XCTAssertFalse(row.sizeIsExact)
        XCTAssertEqual(appState.directorySizeRevisions.value(for: parent.path), initialRevision)
        appState.displayedRightFiles = []
        await scanner.stopBatchFlushTimer()
        await service.removePersistentCache(affectedBy: [parent])
        await service.invalidateCache(affectedBy: [parent])
        let uncached = await service.requestSizeResult(for: parent)
        XCTAssertEqual(uncached.status, "exact", "unknown size must be determined immediately after event invalidation")
        XCTAssertEqual(uncached.size, 5)
        await service.removePersistentCache(affectedBy: [root, parent])
    }

    // MARK: - Full Refresh Hydration
    func testRefreshHydratesStableValueAsStale() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DirectorySizeCacheTests-\(UUID().uuidString)", isDirectory: true)
        let parent = root.appendingPathComponent("parent", isDirectory: true)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data(repeating: 1, count: 5).write(to: parent.appendingPathComponent("small.bin"))
        let service = DirectorySizeService.shared
        await service.releaseMemoryCache()
        await service.removePersistentCache(affectedBy: [parent])
        _ = await service.requestSizeResult(for: parent)
        let appState = AppState()
        let scanner = try XCTUnwrap(appState.scanner)
        let stale = CustomFile(path: parent.path)
        stale.cachedDirectorySize = 5
        stale.sizeIsExact = true
        appState.displayedRightFiles = [stale]
        await scanner.invalidatePanelDirectorySizes(at: root.path)
        XCTAssertEqual(stale.cachedDirectorySize, 5)
        XCTAssertFalse(stale.sizeIsExact)
        let fresh = CustomFile(path: parent.path)
        _ = await service.hydrateCachedSizes(for: [fresh])
        XCTAssertEqual(fresh.cachedDirectorySize, 5)
        XCTAssertFalse(fresh.sizeIsExact)
        appState.displayedRightFiles = []
        appState.directorySizeRevisions.bump(for: [parent.path])
        await service.removePersistentCache(affectedBy: [root, parent])
    }

    // MARK: - Arbitrary Symlink Spelling
    func testArbitrarySymlinkEventPathMapsToPanelSpelling() {
        let mapped = DirectorySizeRevisionStore.originalPath(for: "/real/volume/parent/child", watchedPath: "/Volumes/Alias", streamPath: "/real/volume")
        XCTAssertEqual(mapped, "/Volumes/Alias/parent/child")
        let unrelated = DirectorySizeRevisionStore.originalPath(for: "/elsewhere/file", watchedPath: "/Volumes/Alias", streamPath: "/real/volume")
        XCTAssertEqual(unrelated, "/elsewhere/file")
    }

    // MARK: - Delayed Revision Coalescing
    func testDelayedRevisionCoalescesAndImmediateBumpCancelsPending() async {
        let store = DirectorySizeRevisionStore()
        let path = "/tmp/\(UUID().uuidString)"
        let expectation = expectation(description: "delayed revision")
        store.scheduleBump(for: [path], after: 0.01)
        store.scheduleBump(for: [path], after: 0.2)
        Task { @MainActor in
            let deadline = Date().addingTimeInterval(1)
            while store.value(for: path) == 0 && Date() < deadline {
                try? await Task.sleep(for: .milliseconds(5))
            }
            XCTAssertEqual(store.value(for: path), 1)
            expectation.fulfill()
        }
        await fulfillment(of: [expectation], timeout: 2)
        store.scheduleBump(for: [path], after: 0.05)
        store.bump(for: [path])
        try? await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(store.value(for: path), 2)
    }

    private nonisolated static func alternateFirmlinkPath(_ path: String) -> String {
        if path.hasPrefix("/private/tmp/") {
            return "/tmp/" + String(path.dropFirst("/private/tmp/".count))
        }
        if path.hasPrefix("/tmp/") {
            return "/private/tmp/" + String(path.dropFirst("/tmp/".count))
        }
        return path
    }
}

// MARK: - Progress Discovery Tests

@MainActor
final class ProgressDiscoveryTests: XCTestCase {
    func testUnknownTotalHasNoPercentOrETA() {
        let progress = FileOpProgress(totalFiles: 0, totalBytes: 0, type: .copy, destination: nil)
        progress.beginDiscovery(files: 0, bytes: 0, directoryEstimateBytes: 0, directoryEstimatesAreRecursive: false)
        progress.addDiscovered(files: 12, bytes: 2048)
        progress.fileCompleted(name: "a", success: true)
        progress.add(bytes: 1024)
        XCTAssertNil(progress.computeETA(now: Date()))
        XCTAssertTrue(progress.showsInformativeStatus)
        let status = progress.informativeStatusText(eta: nil)
        XCTAssertTrue(status.contains("12 files discovered"))
        XCTAssertTrue(status.contains("1 copied"))
        XCTAssertFalse(status.contains("%"))
        XCTAssertFalse(status.contains("ETA"))
        progress.usesProgressPanel = true
        progress.updateProgressDisplay(eta: nil)
        XCTAssertEqual(progress.displayedFraction, 0)
    }

    func testExactRecursiveEstimateKeepsDeterminateProgress() {
        let megabyte: Int64 = 1024 * 1024
        let progress = FileOpProgress(totalFiles: 0, totalBytes: 0, type: .copy, destination: nil)
        progress.beginDiscovery(files: 1, bytes: 0, directoryEstimateBytes: 300 * megabyte, directoryEstimatesAreRecursive: true)
        progress.add(bytes: 100 * megabyte)
        XCTAssertTrue(progress.hasExactProgressTotal)
        XCTAssertNotNil(progress.computeETA(now: Date()))
        progress.usesProgressPanel = true
        progress.updateProgressDisplay(eta: nil)
        XCTAssertGreaterThan(progress.displayedFraction, 0)
    }

    // MARK: - Completed Summary
    func testCompletedPanelShowsSummaryAndBlocksLateUpdates() {
        let progress = FileOpProgress(totalFiles: 2, totalBytes: 0, type: .copy, destination: nil)
        progress.processedFiles = 2
        progress.skippedFiles = 3
        progress.complete()
        let summary = progress.panelCompletionSummary
        XCTAssertTrue(summary.contains("2 copied · 3 skipped") && summary.contains("elapsed"))
        let panel = ProgressPanel()
        let title = NSTextField(), status = NSTextField()
        panel.titleLabel = title
        panel.statusLabel = status
        panel.finish(success: true, message: summary, autoClose: false, title: progress.operationType.completedTitle)
        XCTAssertEqual(title.stringValue, "Copy completed")
        panel.updateStatus("Copying…")
        XCTAssertEqual(status.stringValue, summary)
    }
}
