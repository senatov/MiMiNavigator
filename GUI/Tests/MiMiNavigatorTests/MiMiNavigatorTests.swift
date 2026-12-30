//
//  MiMiNavigatorTests.swift
//  MiMiNavigatorTests
//
//  Created by Iakov Senatov on 06.08.24.
//

import CoreServices
import FileModelKit
import XCTest
import Citadel
import NIO

@testable import MiMiNavigator

final class MiMiNavigatorTests: XCTestCase {
    // MARK: - Column Auto Fit
    func testAutoFitKeepsLongNameInsidePanel() {
        let fixedColumns: [FittedColumn] = [
            .init(id: .dateModified, width: 123),
            .init(id: .size, width: 77),
            .init(id: .kind, width: 64),
            .init(id: .permissions, width: 83),
            .init(id: .owner, width: 54),
        ]
        let nameWidth = ColumnAutoFitLayout.nameWidth(
            calculatedNameWidth: 324,
            containerWidth: 787,
            fixedColumns: fixedColumns
        )
        XCTAssertEqual(nameWidth, 285)
        XCTAssertEqual(
            nameWidth + ColumnAutoFitLayout.totalFixedWidth(fixedColumns)
                + ColumnAutoFitLayout.dividerTotal(for: fixedColumns.count)
                + 2 * ColumnAutoFitMetrics.namePadding + ColumnAutoFitMetrics.trailingGripWidth + ScrollBarConfig.trackWidth,
            787
        )
    }
    func testChildCountColumnFollowsDirectoryPresenceWithoutChangingPreference() throws {
        let layout = ColumnLayoutModel(panelSide: .left)
        let index = try XCTUnwrap(layout.columns.firstIndex(where: { $0.id == .childCount }))
        layout.columns[index].isVisible = true
        layout.setContainsDirectories(false)
        XCTAssertFalse(layout.visibleColumns.contains(where: { $0.id == .childCount }))
        XCTAssertTrue(layout.configuredVisibleColumns.contains(where: { $0.id == .childCount }))
        layout.setContainsDirectories(true)
        XCTAssertTrue(layout.visibleColumns.contains(where: { $0.id == .childCount }))
        layout.columns[index].isVisible = false
        layout.setContainsDirectories(false)
        layout.setContainsDirectories(true)
        XCTAssertFalse(layout.visibleColumns.contains(where: { $0.id == .childCount }))
    }
    func testPermissionsColumnFollowsAvailableDataWithoutChangingPreference() throws {
        let layout = ColumnLayoutModel(panelSide: .right)
        let index = try XCTUnwrap(layout.columns.firstIndex(where: { $0.id == .permissions }))
        layout.columns[index].isVisible = true
        layout.setContainsUsablePermissions(false)
        XCTAssertFalse(layout.visibleColumns.contains(where: { $0.id == .permissions }))
        XCTAssertTrue(layout.configuredVisibleColumns.contains(where: { $0.id == .permissions }))
        layout.setContainsUsablePermissions(true)
        XCTAssertTrue(layout.visibleColumns.contains(where: { $0.id == .permissions }))
        layout.columns[index].isVisible = false
        layout.setContainsUsablePermissions(false)
        layout.setContainsUsablePermissions(true)
        XCTAssertFalse(layout.visibleColumns.contains(where: { $0.id == .permissions }))
    }

    @MainActor
    func testKindWidthIncludesRenderedPaddingAndTextReserve() {
        let padding = ColumnID.kind.contentPadding.leading + ColumnID.kind.contentPadding.trailing
        XCTAssertEqual(
            ColumnAutoFitMeasurer.renderedContentInsetWidth(for: .kind),
            padding + ColumnAutoFitMetrics.textRenderingReserve
        )
        XCTAssertGreaterThanOrEqual(
            ColumnAutoFitMeasurer.minimumAutoFitWidth(for: .kind),
            ColumnID.kind.minHeaderWidth
        )
    }
    // MARK: - Cloud Link Alias
    func testCloudLinkAliasesUseThreeShortLatinWords() {
        let latinLetters = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz")
        let aliasLetters = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")
        XCTAssertEqual(CloudLinkAliasWords.standard.count, 1_295)
        XCTAssertEqual(CloudLinkAliasWords.compact.count, 82)
        for _ in 0..<1_000 {
            let words = CloudLinkShortener.makeAliasWords()
            XCTAssertTrue((1..<6).contains(words.first.count))
            XCTAssertTrue((1..<6).contains(words.second.count))
            XCTAssertTrue((1..<4).contains(words.third.count))
            XCTAssertTrue([words.first, words.second, words.third].allSatisfy {
                $0.unicodeScalars.allSatisfy(latinLetters.contains)
            })
            let alias = CloudLinkShortener.makeAlias()
            XCTAssertTrue(alias.hasPrefix("mimiNavi"))
            XCTAssertTrue(alias.unicodeScalars.allSatisfy(aliasLetters.contains))
        }
    }
    // MARK: - Transfer Validation
    func testRecursiveAndSiblingDrops() {
        let source = URL(fileURLWithPath: "/Users/test/books")
        XCTAssertFalse(DragDropManager.canTransfer(sourceURLs: [source], destination: source))
        XCTAssertFalse(DragDropManager.canTransfer(sourceURLs: [source], destination: source.appendingPathComponent("nested")))
        XCTAssertTrue(DragDropManager.canTransfer(sourceURLs: [source], destination: URL(fileURLWithPath: "/Users/test/bookshelf")))
    }
    // MARK: - Remote Recursion
    func testRemoteDescendantRequiresMatchingOrigin() throws {
        let source = try XCTUnwrap(URL(string: "sftp://a/books"))
        let child = try XCTUnwrap(URL(string: "sftp://a/books/sub"))
        let other = try XCTUnwrap(URL(string: "sftp://b/books/sub"))
        XCTAssertFalse(DragDropManager.canTransfer(sourceURLs: [source], destination: child))
        XCTAssertTrue(DragDropManager.canTransfer(sourceURLs: [source], destination: other))
    }
    func testDragDropRejectsTransferIntoSameDirectory() {
        let source = URL(fileURLWithPath: "/Users/test/Pictures/photo.jpg")
        let destination = URL(fileURLWithPath: "/Users/test/Pictures", isDirectory: true)
        XCTAssertTrue(DragDropManager.isNoOpTransfer(sourceURLs: [source], destination: destination))
    }
    func testDragDropAllowsTransferIntoDifferentDirectory() {
        let source = URL(fileURLWithPath: "/Users/test/Pictures/photo.jpg")
        let destination = URL(fileURLWithPath: "/Users/test/Archive", isDirectory: true)
        XCTAssertFalse(DragDropManager.isNoOpTransfer(sourceURLs: [source], destination: destination))
    }
    func testDragDropRequiresEverySourceToComeFromDestination() {
        let sources = [
            URL(fileURLWithPath: "/Users/test/Pictures/first.jpg"),
            URL(fileURLWithPath: "/Users/test/Other/second.jpg")
        ]
        let destination = URL(fileURLWithPath: "/Users/test/Pictures", isDirectory: true)
        XCTAssertFalse(DragDropManager.isNoOpTransfer(sourceURLs: sources, destination: destination))
    }
    func testRemoteDragDropDistinguishesServersWithIdenticalPaths() {
        let source = URL(string: "sftp://alice@first.example/tmp/report.txt")!
        let sameServer = URL(string: "sftp://alice@first.example/tmp")!
        let otherServer = URL(string: "sftp://bob@second.example/tmp")!
        XCTAssertTrue(DragDropManager.isNoOpTransfer(sourceURLs: [source], destination: sameServer))
        XCTAssertFalse(DragDropManager.isNoOpTransfer(sourceURLs: [source], destination: otherServer))
    }
    func testRemoteDropTargetKeepsPanelConnection() {
        let panel = URL(string: "sftp://bob@second.example/tmp")!
        let target = AppState.remoteURL(for: "/tmp/archive folder", relativeTo: panel)
        XCTAssertEqual(target?.host, "second.example")
        XCTAssertEqual(target?.user, "bob")
        XCTAssertEqual(target?.path, "/tmp/archive folder")
    }

    func testRepeatedRemotePasteGetsNextAvailableName() {
        let existing: Set<String> = ["report.log", "report (2).log", "report (3).log"]
        XCTAssertEqual(RemoteTransferNameResolver.uniqueName("report.log", isDirectory: false, existingNames: existing), "report (4).log")
        XCTAssertEqual(RemoteTransferNameResolver.uniqueName("folder", isDirectory: true, existingNames: ["folder"]), "folder (2)")
    }

    func testArchiveIconFamiliesAndEncryptedOverride() {
        XCTAssertEqual(SmartIconService.archiveIconAssetName(for: "zip", isEncrypted: false), "ArchiveSystem")
        XCTAssertEqual(SmartIconService.archiveIconAssetName(for: "dmg", isEncrypted: false), "DiskImageInstaller")
        XCTAssertEqual(SmartIconService.archiveIconAssetName(for: "rar", isEncrypted: false), "ArchiveClamp")
        XCTAssertEqual(SmartIconService.archiveIconAssetName(for: "pkg", isEncrypted: false), "ArchiveSystem")
        XCTAssertEqual(SmartIconService.archiveIconAssetName(for: "zip", isEncrypted: true), "ArchiveEncrypted")
        XCTAssertEqual(SmartIconService.archiveIconAssetName(for: "rar", isEncrypted: true), "ArchiveEncrypted")
    }

    func testSystemIconNormalizerKeepsCroppedArtworkPixelExact() {
        let square = SystemIconNormalizer.fittedDestinationRect(
            for: CGRect(x: 10, y: 10, width: 16, height: 16),
            pixelDimension: 36
        )
        XCTAssertEqual(square.width, 16, accuracy: 0.01)
        XCTAssertEqual(square.height, 16, accuracy: 0.01)
        XCTAssertEqual(square.midX, 18, accuracy: 0.01)
        XCTAssertEqual(square.midY, 18, accuracy: 0.01)
        let wide = SystemIconNormalizer.fittedDestinationRect(
            for: CGRect(x: 10, y: 10, width: 16, height: 8),
            pixelDimension: 36
        )
        XCTAssertEqual(wide.width, 16, accuracy: 0.01)
        XCTAssertEqual(wide.height, 8, accuracy: 0.01)
        XCTAssertEqual(wide.midX, 18, accuracy: 0.01)
        let oversized = SystemIconNormalizer.fittedDestinationRect(
            for: CGRect(x: 0, y: 0, width: 40, height: 40),
            pixelDimension: 36
        )
        XCTAssertEqual(oversized.width, 36, accuracy: 0.01)
        XCTAssertEqual(oversized.height, 36, accuracy: 0.01)
    }

    func testSFTPStatVParsesRawAndWrappedPayloads() throws {
        let fields: [UInt64] = [4096, 4096, 1_000_000, 500_000, 400_000, 100_000, 90_000, 80_000, 42, 1, 255]
        var raw = ByteBufferAllocator().buffer(capacity: 128)
        for field in fields { raw.writeInteger(field) }
        let stats = try SFTPStatVFS(buffer: raw)
        XCTAssertEqual(stats.blockSize, 4096)
        XCTAssertEqual(stats.fragmentSize, 4096)
        XCTAssertEqual(stats.blocksAvailable, 400_000)
        XCTAssertEqual(stats.freeBytes, 400_000 * 4096)
        XCTAssertEqual(stats.totalBytes, 1_000_000 * 4096)
        var wrapped = ByteBufferAllocator().buffer(capacity: 128)
        var payload = ByteBufferAllocator().buffer(capacity: 128)
        for field in fields { payload.writeInteger(field) }
        wrapped.writeInteger(UInt32(payload.readableBytes))
        wrapped.writeBuffer(&payload)
        let wrappedStats = try SFTPStatVFS(buffer: wrapped)
        XCTAssertEqual(wrappedStats.freeBytes, stats.freeBytes)
        XCTAssertEqual(wrappedStats.totalBytes, stats.totalBytes)
        var short = ByteBufferAllocator().buffer(capacity: 16)
        short.writeInteger(UInt64(1))
        XCTAssertThrowsError(try SFTPStatVFS(buffer: short))
    }

    func testSearchMatcherIgnoresCaseAndWhitespace() {
        XCTAssertTrue(SearchTextMatcher.matches("Calculate folder sizes", query: "FoL DeR"))
        XCTAssertTrue(SearchTextMatcher.matches("Calculate folder sizes", query: "fold siz"))
        let source = "Первый Михаил и второй Михаил"
        let first = SearchTextMatcher.range(in: source, query: "МИ ХА", after: 0, backwards: false)
        XCTAssertEqual(first.map { (source as NSString).substring(with: $0) }, "Миха")
        let last = SearchTextMatcher.range(in: source, query: "миха", after: (source as NSString).length, backwards: true)
        XCTAssertEqual(last.map { (source as NSString).substring(with: $0) }, "Миха")
        XCTAssertNotEqual(first, last)
    }

    func testArchiveRootTransferUsesDirectoryContainingArchive() {
        let tempRoot = URL(fileURLWithPath: "/private/var/folders/T/MiMiNavigator_archives/session", isDirectory: true)
        let archive = URL(fileURLWithPath: "/Users/senat/Downloads/book.zip")
        var state = ArchiveNavigationState()
        state.enterArchive(archiveURL: archive, tempDir: tempRoot)
        let file = CustomFile(path: tempRoot.appendingPathComponent("book.fb2").path)
        let resolved = ArchiveTransferDestinationResolver.resolve(
            files: [file],
            destination: tempRoot,
            archiveStates: [state]
        )
        XCTAssertEqual(resolved.path, "/Users/senat/Downloads")
    }

    func testArchiveNestedTransferKeepsInternalParent() {
        let tempRoot = URL(fileURLWithPath: "/private/var/folders/T/MiMiNavigator_archives/session", isDirectory: true)
        let nested = tempRoot.appendingPathComponent("Books", isDirectory: true)
        let archive = URL(fileURLWithPath: "/Users/senat/Downloads/book.zip")
        var state = ArchiveNavigationState()
        state.enterArchive(archiveURL: archive, tempDir: tempRoot)
        let file = CustomFile(path: nested.appendingPathComponent("book.fb2").path)
        let resolved = ArchiveTransferDestinationResolver.resolve(
            files: [file],
            destination: tempRoot,
            archiveStates: [state]
        )
        XCTAssertEqual(resolved, tempRoot)
    }

    func testArchiveTempPathMatchesMacOSVarFirmlink() {
        XCTAssertTrue(
            ArchiveSessionStore.path(
                "/private/var/folders/session/file.fb2",
                isInside: "/var/folders/session"
            )
        )
        XCTAssertFalse(
            ArchiveSessionStore.path(
                "/private/var/folders/session-sibling/file.fb2",
                isInside: "/var/folders/session"
            )
        )
    }

    func testLocalParentStripResolvesParentDirectory() {
        let current = URL(fileURLWithPath: "/Users/senat/Downloads/Umsaetze_08_2026", isDirectory: true)
        XCTAssertEqual(
            DragDropTargetResolver.parentDestination(currentURL: current),
            URL(fileURLWithPath: "/Users/senat/Downloads", isDirectory: true)
        )
    }

    func testFilesystemRootHasNoParentDropDestination() {
        XCTAssertNil(
            DragDropTargetResolver.parentDestination(
                currentURL: URL(fileURLWithPath: "/", isDirectory: true)
            )
        )
    }

}

// MARK: - Panel History Snapshot Tests
@MainActor
final class PanelHistorySnapshotTests: XCTestCase {
    // MARK: - Selection History Limits
    func testSelectionHistoryLimitAndExpiry() {
        let state = AppState()
        for i in 0..<25 {
            state.rememberSelectionURL(URL(fileURLWithPath: "/tmp/entry"), in: "/tmp/dir-\(i)", on: .left)
        }
        XCTAssertEqual(state.directorySelectionRestore[.left]?.count, 10)
        XCTAssertNil(state.directorySelectionRestore[.left]?["/tmp/dir-0"])
        let path = state.path(for: .left)
        state.rememberSelectionURL(URL(fileURLWithPath: "/tmp/missing"), in: path, on: .left)
        state.setLoading(.left, true)
        state.restoreRememberedSelection(in: path, on: .left)
        XCTAssertNotNil(state.directorySelectionRestore[.left]?[path])
        state.setLoading(.left, false)
        state.restoreRememberedSelection(in: path, on: .left)
        XCTAssertNil(state.directorySelectionRestore[.left]?[path])
    }
    // MARK: - Back, Forward, and Persistence
    func testPanelHistoryRestoresStateAfterBackForwardAndReload() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let first = root.appendingPathComponent("first", isDirectory: true)
        let second = root.appendingPathComponent("second", isDirectory: true)
        try FileManager.default.createDirectory(at: first, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: second, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let storageKey = "PanelNavigationHistory.test.\(UUID().uuidString)"
        let history = PanelNavigationHistory(panel: .left, storageKey: storageKey)
        history.navigateTo(first)
        let firstState = PanelHistorySnapshot(sortKey: "date", sortAscending: false,
                                              selectedPath: first.appendingPathComponent("selected.txt").path,
                                              viewMode: .thumbnail)
        history.setSnapshot(firstState, for: first)
        history.navigateTo(second)
        let secondState = PanelHistorySnapshot(sortKey: "size", sortAscending: true,
                                               selectedPath: nil, viewMode: .tree)
        history.setSnapshot(secondState, for: second)
        XCTAssertEqual(history.goBack(), first)
        XCTAssertEqual(history.snapshot(for: first), firstState)
        XCTAssertEqual(history.goForward(), second)
        XCTAssertEqual(history.snapshot(for: second), secondState)
        XCTAssertTrue(history.jumpTo(second))
        let stored = try XCTUnwrap(MiMiDefaults.shared.dictionary(forKey: storageKey))
        XCTAssertTrue(JSONSerialization.isValidJSONObject([storageKey: stored]))
        XCTAssertNotNil(stored["snapshots"] as? String)
        let jsonURL = root.appendingPathComponent("history.json")
        try SafeJSONStorage.writeJSONObject([storageKey: stored], to: jsonURL, label: "history test")
        XCTAssertThrowsError(try SafeJSONStorage.writeJSONObject(
            ["invalid": ["data": Data([1, 2, 3])]], to: jsonURL, label: "history test"))
        let reloaded = PanelNavigationHistory(panel: .left, storageKey: storageKey)
        XCTAssertEqual(reloaded.snapshot(for: first), firstState)
        XCTAssertEqual(reloaded.snapshot(for: second), secondState)
        XCTAssertEqual(reloaded.goBack(), first)
        MiMiDefaults.shared.removeObject(forKey: storageKey)
    }
}

// MARK: - FSEvents Continuity Tests
final class FSEventsContinuityTests: XCTestCase {
    // MARK: - Dropped and Root Events
    func testContinuityFlagsRequireFullRescan() {
        let ordinary = FSEventStreamEventFlags(kFSEventStreamEventFlagItemModified)
        let dropped = FSEventStreamEventFlags(kFSEventStreamEventFlagUserDropped)
        let rootChanged = FSEventStreamEventFlags(kFSEventStreamEventFlagRootChanged)
        XCTAssertFalse(FSEventsFlagDescriber.requiresFullRescan([ordinary]))
        XCTAssertTrue(FSEventsFlagDescriber.requiresFullRescan([ordinary, dropped]))
        XCTAssertTrue(FSEventsFlagDescriber.requiresFullRescan([rootChanged]))
    }
    // MARK: - Broken Symbolic Link
    func testBrokenSymbolicLinkIsExistingEntry() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let link = root.appendingPathComponent("broken-link")
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "missing-target")
        XCTAssertFalse(FileManager.default.fileExists(atPath: link.path))
        XCTAssertTrue(FSEventsDirectoryWatcher.entryExists(at: link.path))
        try FileManager.default.removeItem(at: link)
        XCTAssertFalse(FSEventsDirectoryWatcher.entryExists(at: link.path))
    }
    // MARK: - Live log feedback
    func testLogWritesDoNotRepublishTemporaryDirectory() {
        let watcher = FSEventsDirectoryWatcher { _ in }
        let changed = FSEventStreamEventFlags(kFSEventStreamEventFlagItemModified)
        let renamed = FSEventStreamEventFlags(kFSEventStreamEventFlagItemRenamed)
        for folder in ["/tmp", "/private/tmp"] {
            let log = folder + "/MiMiNavigator.log"
            let neighbor = folder + "/other.log"
            let append = changed | FSEventStreamEventFlags(kFSEventStreamEventFlagItemCreated)
            XCTAssertTrue(watcher.filteredEvents(paths: [log], flags: [append], watchedPath: folder).paths.isEmpty)
            let batch = watcher.filteredEvents(paths: [folder, log, neighbor], flags: [changed, changed, changed], watchedPath: folder)
            XCTAssertEqual(batch.paths, [neighbor])
            XCTAssertEqual(batch.flags, [changed])
            XCTAssertEqual(watcher.filteredEvents(paths: [log], flags: [renamed], watchedPath: folder).paths, [log])
        }
    }
    // MARK: - Watched Application Directory
    func testApplicationEventsRemainVisibleWhenBrowsingTheirDirectory() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let watched = home.appendingPathComponent("Library/Caches/MiMiNavigator", isDirectory: true).path
        let child = (watched as NSString).appendingPathComponent("new-file")
        let flags = FSEventStreamEventFlags(kFSEventStreamEventFlagItemCreated)
        let watcher = FSEventsDirectoryWatcher { _ in }
        let inside = watcher.filteredEvents(paths: [child], flags: [flags], watchedPath: watched)
        XCTAssertEqual(inside.paths, [child])
        XCTAssertEqual(inside.flags, [flags])
        let outside = watcher.filteredEvents(paths: [child], flags: [flags], watchedPath: home.path)
        XCTAssertTrue(outside.paths.isEmpty)
    }
}

// MARK: - Thumbnail Grid Metrics Tests
final class ThumbnailGridMetricsTests: XCTestCase {
    // MARK: - Geometry Within Panel
    func testColumnsAndImagesStayInsidePanelAtCommonWidths() {
        for panelWidth: CGFloat in [240, 740, 1000] {
            let metrics = ThumbnailGridMetrics(
                panelWidth: panelWidth,
                preferredSize: 300,
                horizontalPadding: 20,
                columnSpacing: 8
            )
            let occupied = CGFloat(metrics.columnCount) * metrics.columnWidth
                + CGFloat(metrics.columnCount - 1) * 8
            XCTAssertEqual(occupied, metrics.contentWidth, accuracy: 0.01)
            XCTAssertLessThanOrEqual(metrics.contentWidth + 20, panelWidth)
            XCTAssertLessThanOrEqual(metrics.thumbnailSize + 16, metrics.columnWidth)
        }
    }
    // MARK: - Responsive Columns
    func testPanelWidthChangesColumnCount() {
        let narrow = ThumbnailGridMetrics(panelWidth: 240, preferredSize: 300, horizontalPadding: 20, columnSpacing: 8)
        let medium = ThumbnailGridMetrics(panelWidth: 740, preferredSize: 300, horizontalPadding: 20, columnSpacing: 8)
        let wide = ThumbnailGridMetrics(panelWidth: 1000, preferredSize: 300, horizontalPadding: 20, columnSpacing: 8)
        XCTAssertEqual([narrow.columnCount, medium.columnCount, wide.columnCount], [1, 2, 3])
    }
}

// MARK: - File Content Pages
final class FileContentPageTests: XCTestCase {
    // MARK: - Byte Display and UTF-8 Boundary
    func testContentPages() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let text = String(repeating: "a", count: FileContentPage.pageSize - 1) + "📁Hello"
        try Data(text.utf8).write(to: url)
        let first = try FileContentPage(url: url, offset: 0, format: .text)
        XCTAssertEqual(first.content + (try FileContentPage(url: url, offset: UInt64(FileContentPage.pageSize), format: .text)).content, text)
        XCTAssertTrue(try FileContentPage(url: url, offset: 0, format: .hex).content.hasPrefix("000000000000  61 61"))
    }
}
