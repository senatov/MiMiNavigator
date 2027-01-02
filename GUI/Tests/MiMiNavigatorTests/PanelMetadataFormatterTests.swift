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
    // MARK: - Legacy Persistent Entry
    func testLegacyPersistentEntryIsNotTrustedAsExactSize() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DirectorySizeCacheTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.resolvingSymlinksInPath()
        let modified = Date(timeIntervalSince1970: 1_798_859_480)
        try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path)
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let mtime = try XCTUnwrap(attributes[.modificationDate] as? Date)
        let payload = try JSONSerialization.data(withJSONObject: [
            "size": 3_250_862_014,
            "mtime": mtime.timeIntervalSince1970,
        ])
        let store = try XCTUnwrap(ApplicationPersistentCache.shared)
        let namespace = "directory-size-v2"
        try await store.set(namespace: namespace, key: url.path, payload: payload)
        defer {
            Task { try? await store.remove(namespace: namespace, key: url.path) }
        }
        let cached = await DirectorySizeService.shared.cachedSizeIfAvailable(for: url)
        XCTAssertNil(cached)
    }

    // MARK: - Deep Change With Unchanged Root Metadata
    func testDeepChangeInvalidatesVisibleRowAndCachedSize() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DirectorySizeCacheTests-\(UUID().uuidString)", isDirectory: true)
        let parent = root.appendingPathComponent("parent", isDirectory: true)
        let child = parent.appendingPathComponent("child", isDirectory: true)
        try FileManager.default.createDirectory(at: child, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data(repeating: 1, count: 5).write(to: child.appendingPathComponent("small.bin"))
        let initialAttributes = try FileManager.default.attributesOfItem(atPath: parent.path)
        let initialModification = try XCTUnwrap(initialAttributes[.modificationDate] as? Date)
        let initial = await DirectorySizeService.shared.requestSizeResult(for: parent)
        XCTAssertEqual(initial.size, 5)
        let appState = AppState()
        let scanner = try XCTUnwrap(appState.scanner)
        let row = CustomFile(path: parent.path)
        row.cachedChildCount = 1
        row.cachedDirectorySize = 5
        row.cachedShallowSize = 5
        row.sizeIsExact = true
        let initialRevision = appState.directorySizeRevisions.value(for: parent.path)
        try Data(repeating: 2, count: 10).write(to: child.appendingPathComponent("deep.bin"))
        try FileManager.default.setAttributes(
            [.modificationDate: initialModification],
            ofItemAtPath: parent.path
        )
        let patch = FSEventsDirectoryWatcher.DirectoryPatch(
            childCountUpdates: [Self.alternateFirmlinkPath(parent.path): 1],
            addedOrModified: [],
            removedPaths: [],
            watchedPath: Self.alternateFirmlinkPath(root.path),
            needsFullRescan: false
        )
        await scanner.invalidateDirectorySizes(for: patch)
        await scanner.applyChildCountUpdates(patch.childCountUpdates, to: [row])
        XCTAssertEqual(row.cachedChildCount, 1)
        XCTAssertNil(row.cachedDirectorySize)
        XCTAssertNil(row.cachedShallowSize)
        XCTAssertFalse(row.sizeIsExact)
        XCTAssertFalse(row.sizeCalculationStarted)
        XCTAssertEqual(
            appState.directorySizeRevisions.value(for: parent.path),
            initialRevision + 1
        )
        let resized = await DirectorySizeService.shared.requestSizeResult(for: parent)
        XCTAssertEqual(resized.size, 15)
        await DirectorySizeService.shared.invalidateCache(affectedBy: [parent])
    }

    // MARK: - Active Batch Flush
    func testBatchFlushInvalidatesMemoryCache() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DirectorySizeCacheTests-\(UUID().uuidString)", isDirectory: true)
        let parent = root.appendingPathComponent("parent", isDirectory: true)
        let child = parent.appendingPathComponent("child", isDirectory: true)
        try FileManager.default.createDirectory(at: child, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data(repeating: 1, count: 5).write(to: child.appendingPathComponent("small.bin"))
        let appState = AppState()
        let scanner = try XCTUnwrap(appState.scanner)
        await scanner.beginBatchMutation()
        let initial = await DirectorySizeService.shared.requestSizeResult(for: parent)
        XCTAssertEqual(initial.size, 5)
        let row = CustomFile(path: parent.path)
        row.cachedChildCount = 1
        row.cachedDirectorySize = 5
        row.sizeIsExact = true
        appState.displayedRightFiles = [row]
        let initialRevision = appState.directorySizeRevisions.value(for: parent.path)
        let initialAttributes = try FileManager.default.attributesOfItem(atPath: parent.path)
        let initialModification = try XCTUnwrap(initialAttributes[.modificationDate] as? Date)
        try Data(repeating: 2, count: 10).write(to: child.appendingPathComponent("deep.bin"))
        try FileManager.default.setAttributes(
            [.modificationDate: initialModification],
            ofItemAtPath: parent.path
        )
        let patch = FSEventsDirectoryWatcher.DirectoryPatch(
            childCountUpdates: [parent.path: 1],
            addedOrModified: [],
            removedPaths: [],
            watchedPath: root.path,
            needsFullRescan: false
        )
        await scanner.invalidateDirectorySizes(for: patch)
        await scanner.applyChildCountUpdates(patch.childCountUpdates, to: [row])
        let resized = await DirectorySizeService.shared.requestSizeResult(for: parent)
        let revised = appState.directorySizeRevisions.value(for: parent.path)
        await scanner.stopBatchFlushTimer()
        XCTAssertEqual(resized.size, 15)
        XCTAssertEqual(revised, initialRevision + 1)
        XCTAssertNil(row.cachedDirectorySize)
        await DirectorySizeService.shared.invalidateCache(affectedBy: [parent])
    }

    // MARK: - Full Refresh Reuse
    func testFullRefreshDoesNotTransferInvalidatedSize() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DirectorySizeCacheTests-\(UUID().uuidString)", isDirectory: true)
        let parent = root.appendingPathComponent("parent", isDirectory: true)
        let child = parent.appendingPathComponent("child", isDirectory: true)
        try FileManager.default.createDirectory(at: child, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data(repeating: 1, count: 5).write(to: child.appendingPathComponent("small.bin"))
        let appState = AppState()
        let scanner = try XCTUnwrap(appState.scanner)
        let stale = CustomFile(path: parent.path)
        stale.cachedChildCount = 1
        stale.cachedDirectorySize = 5
        stale.cachedShallowSize = 5
        stale.sizeIsExact = true
        appState.displayedRightFiles = [stale]
        await scanner.invalidatePanelDirectorySizes(at: root.path)
        XCTAssertNil(stale.cachedDirectorySize)
        let fresh = CustomFile(path: parent.path)
        fresh.cachedChildCount = 1
        scanner.publishDisplayedFiles([fresh], for: .right)
        XCTAssertNil(fresh.cachedDirectorySize)
        XCTAssertFalse(fresh.sizeIsExact)
        await DirectorySizeService.shared.invalidateCache(affectedBy: [parent])
    }

    // MARK: - Arbitrary Symlink Spelling
    func testArbitrarySymlinkEventPathMapsToPanelSpelling() {
        let mapped = DirectorySizeRevisionStore.originalPath(
            for: "/real/volume/parent/child",
            watchedPath: "/Volumes/Alias",
            streamPath: "/real/volume"
        )
        XCTAssertEqual(mapped, "/Volumes/Alias/parent/child")
        let unrelated = DirectorySizeRevisionStore.originalPath(
            for: "/elsewhere/file",
            watchedPath: "/Volumes/Alias",
            streamPath: "/real/volume"
        )
        XCTAssertEqual(unrelated, "/elsewhere/file")
    }

    // MARK: - Calculation Token Isolation
    func testStaleCalculationTokenCannotClearNewIndicator() {
        let store = DirectorySizeRevisionStore()
        let file = CustomFile(path: "/tmp/example")
        let first = store.beginCalculation(for: file)
        let second = store.beginCalculation(for: file)
        XCTAssertFalse(store.endCalculation(for: file, token: first))
        XCTAssertTrue(store.isCalculating(for: file))
        XCTAssertTrue(store.endCalculation(for: file, token: second))
        XCTAssertFalse(store.isCalculating(for: file))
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

    // MARK: - Indeterminate Detail
    func testIndeterminatePanelPreservesDetailAndCompactHeight() {
        let panel = ProgressPanel()
        let bar = GradientProgressBar(frame: NSRect(x: 0, y: 0, width: 80, height: 12), compact: true)
        panel.progressIndicator = bar
        panel.updateProgress(nil, detail: "Discovering total…")
        XCTAssertEqual(bar.detailText, "Discovering total…")
        XCTAssertTrue(bar.isIndeterminate)
        XCTAssertEqual(bar.intrinsicContentSize.height, 12)
        bar.layoutSubtreeIfNeeded()
    }
}
