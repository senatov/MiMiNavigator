// DirectorySizeCalculatorTests.swift
// MiMiNavigatorTests

import SQLite3
import AppKit
import SwiftUI
import Foundation
import FileModelKit
import Testing
import XCTest
@testable import MiMiNavigator

// MARK: - Directory Size Calculator Tests
struct DirectorySizeCalculatorTests {
    @Test func countsLogicalBytesIncludingHiddenAndPackageContents() async throws {
        let root = try makeFixtureDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let cancellation = DirectorySizeCancellationState()
        let displaySize = DirectorySizeNativeCalculator.directorySize(root, cancellation: cancellation)
        let fallbackSize = DirectorySizeNativeCalculator.fallbackDirectorySize(root, cancellation: cancellation)
        let operationScan = await DirSizeCalculator.scan([root])
        #expect(displaySize.size == 33)
        #expect(displaySize.status == "exact")
        #expect(fallbackSize == 33)
        #expect(operationScan.totalBytes == 33)
    }
    @Test func returnsUnavailableWhenCancelled() throws {
        let root = try makeFixtureDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let cancellation = DirectorySizeCancellationState()
        cancellation.cancel()
        let size = DirectorySizeNativeCalculator.directorySize(root, cancellation: cancellation)
        #expect(size.isCancelled)
        #expect(size.size == DirectorySizeService.unavailableSize)
    }
    @Test func distinguishesScanBudgetFromUnreadableDirectory() throws {
        let root = try makeFixtureDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        for index in 0..<520 {
            let file = root.appendingPathComponent("entry-\(index)")
            try Data().write(to: file)
        }
        let result = DirectorySizeNativeCalculator.directorySize(
            root,
            cancellation: DirectorySizeCancellationState(),
            maximumEntryCount: 1,
            maximumDuration: 8
        )
        #expect(result.isBudgetExceeded)
        #expect(result.size == DirectorySizeService.unavailableSize)
    }
    // MARK: - Fixture
    private func makeFixtureDirectory() throws -> URL {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory.appendingPathComponent("MiMiDirectorySizeTests-\(UUID().uuidString)")
        let package = root.appendingPathComponent("Sample.app", isDirectory: true)
        try fileManager.createDirectory(at: package, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 10).write(to: root.appendingPathComponent("visible.bin"))
        try Data(repeating: 2, count: 11).write(to: root.appendingPathComponent(".hidden.bin"))
        try Data(repeating: 3, count: 12).write(to: package.appendingPathComponent("payload.bin"))
        return root
    }
}

// MARK: - Large Directory Policy Tests
struct LargeDirectoryPolicyTests {
    @Test func keepsSmallDirectoriesComplete() {
        #expect(LargeDirectoryPolicy.visibleWindow(count: 1_999, firstVisible: 900, visibleCount: 30) == (0..<1_999))
        #expect(LargeDirectoryPolicy.mode(for: 1_999) == "standard")
        #expect(LargeDirectoryPolicy.mode(for: 2_000) == "large")
        #expect(LargeDirectoryPolicy.mode(for: 49_999) == "large")
        #expect(LargeDirectoryPolicy.mode(for: 50_000) == "very-large")
    }
    @Test func boundsVisibleRowsAtTheStartMiddleAndEnd() {
        #expect(LargeDirectoryPolicy.visibleWindow(count: 19_367, firstVisible: 0, visibleCount: 30) == (0..<120))
        #expect(LargeDirectoryPolicy.visibleWindow(count: 19_367, firstVisible: 10_000, visibleCount: 30) == (9_910..<10_120))
        #expect(LargeDirectoryPolicy.visibleWindow(count: 200_000, firstVisible: 199_990, visibleCount: 30) == (199_900..<200_000))
    }
    @Test func samplesTheRestWithoutIncludingVisibleRows() {
        let items = Array(0..<200_000)
        let window = LargeDirectoryPolicy.visibleWindow(count: items.count, firstVisible: 100_000, visibleCount: 30)
        let sample = LargeDirectoryPolicy.backgroundSample(from: items, excluding: window)
        #expect(sample.count <= LargeDirectoryPolicy.backgroundSampleCount)
        #expect(sample.allSatisfy { !window.contains($0) })
        #expect(sample.first == 0)
        #expect(sample.last ?? 0 > 190_000)
    }
    @Test func samplesAcrossWindowEdgesWithoutScanningEveryEntry() {
        let items = Array(0..<1_000)
        let middle = LargeDirectoryPolicy.backgroundSample(from: items, excluding: 400..<500)
        #expect(middle.count == 300)
        #expect(middle[133] == 399)
        #expect(middle[134] == 502)
        #expect(middle.last == 997)
        #expect(LargeDirectoryPolicy.backgroundSample(from: items, excluding: 0..<100).first == 100)
        #expect(LargeDirectoryPolicy.backgroundSample(from: items, excluding: 900..<1_000).last == 897)
        #expect(LargeDirectoryPolicy.backgroundSample(from: items, excluding: 0..<1_000).isEmpty)
        #expect(LargeDirectoryPolicy.backgroundSample(from: items, excluding: 1_100..<1_200).first == 0)
    }
}

// MARK: - File Table Sorted Snapshot Tests
struct FileTableSortedSnapshotTests {
    @Test func keepsSortedRowsAndExcludesSyntheticParent() {
        let root = "/tmp/mimi-sorted-snapshot-test"
        let alpha = CustomFile(name: "alpha.txt", path: "\(root)/alpha.txt")
        let beta = CustomFile(name: "beta.txt", path: "\(root)/beta.txt")
        let parent = ParentDirectoryEntry.make(for: root)
        let sorter = TableFileSorter(sortKey: .name, ascending: true, excludeDirectoriesFromSorting: true, directoryNameAscending: true)
        let flat = FileTableSortedSnapshot.build(files: [beta, alpha], sorter: sorter)
        let withParent = FileTableSortedSnapshot.build(files: [beta, parent, alpha], sorter: sorter)
        #expect(flat.rows.map(\.nameStr) == ["alpha.txt", "beta.txt"])
        #expect(withParent.rows.map(\.nameStr) == ["alpha.txt", "beta.txt"])
        #expect(withParent.indexByID[alpha.id] == 0)
        #expect(withParent.indexByID[beta.id] == 1)
        #expect(withParent.indexByID[parent.id] == nil)
    }

    @Test func acceptsPresortedLargeInputAndResortsForChangedDirection() {
        let root = "/tmp/mimi-sorted-snapshot-test"
        let files = (0..<2_000).map { index in
            CustomFile(name: String(format: "file-%04d.txt", index), path: "\(root)/file-\(index).txt")
        }
        let ascending = TableFileSorter(sortKey: .name, ascending: true, excludeDirectoriesFromSorting: true, directoryNameAscending: true)
        let descending = TableFileSorter(sortKey: .name, ascending: false, excludeDirectoriesFromSorting: true, directoryNameAscending: true)
        let presorted = FileTableSortedSnapshot.build(files: files, sorter: ascending)
        let reversed = FileTableSortedSnapshot.build(files: files, sorter: descending)
        #expect(presorted.reusedInputOrder)
        #expect(!reversed.reusedInputOrder)
        #expect(presorted.rows.first?.nameStr == "file-0000.txt")
        #expect(presorted.rows.last?.nameStr == "file-1999.txt")
        #expect(reversed.rows.first?.nameStr == "file-1999.txt")
        #expect(reversed.rows.last?.nameStr == "file-0000.txt")
        #expect(reversed.indexByID[files[0].id] == 1_999)
    }
}

// MARK: - Scanner Publication Preparation Tests
struct ScannerPublicationPreparationTests {
    @Test func keepsFlatInputAndNormalizesDuplicateParentEntries() {
        let root = "/tmp/mimi-publish-preparation-test"
        let alpha = CustomFile(name: "alpha.txt", path: "\(root)/alpha.txt")
        let beta = CustomFile(name: "beta.txt", path: "\(root)/beta.txt")
        let parent = ParentDirectoryEntry.make(for: root)
        let flat = DualDirectoryScanner.sanitizedPublishedFiles(from: [alpha, beta])
        let nested = DualDirectoryScanner.sanitizedPublishedFiles(from: [alpha, parent, beta, parent])
        #expect(flat.map(\.id) == [alpha.id, beta.id])
        #expect(nested.map(\.id) == [parent.id, alpha.id, beta.id])
    }
}

// MARK: - LocalCommandsTests
@MainActor final class LocalCommandsTests: XCTestCase {
    private let fm = FileManager.default

    // MARK: - Shelf
    func testShelfPersistsUniquePathsAndLeavesOriginalsAlone() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let root = try fixture()
        defer { try? fm.removeItem(at: root) }
        let item = root.appendingPathComponent("a")
        try Data([1]).write(to: item)
        let shelf = FileShelf(defaults: defaults)
        shelf.add([item, item])
        let restored = FileShelf(defaults: defaults)
        XCTAssertEqual(restored.urls.map(\.path), [item.standardizedFileURL.path])
        restored.remove(Set(restored.urls))
        XCTAssertTrue(FileShelf(defaults: defaults).urls.isEmpty)
        XCTAssertEqual(try Data(contentsOf: item), Data([1]))
    }

    // MARK: - Undo and redo
    func testUndoRedoAndReplacedSource() async throws {
        let root = try fixture()
        defer { try? fm.removeItem(at: root) }
        let source = root.appendingPathComponent("original")
        let current = root.appendingPathComponent("renamed")
        try Data([1]).write(to: current)
        let history = OperationHistory()
        let step = OperationHistory.Step(current, source)
        let action = try XCTUnwrap(history.register("Rename", [step]) {})
        action.action()
        while history.busy { await Task.yield() }
        XCTAssertEqual(try Data(contentsOf: source), Data([1]))
        XCTAssertFalse(action.isAvailable())
        history.perform(redoing: true)
        while history.busy { await Task.yield() }
        XCTAssertEqual(try Data(contentsOf: current), Data([1]))
        try fm.moveItem(at: current, to: root.appendingPathComponent("other"))
        try Data([2]).write(to: current)
        XCTAssertFalse(step.available)
    }

    // MARK: - Open file query
    func testOpenFileQueryFindsCurrentProcess() async throws {
        let root = try fixture()
        defer { try? fm.removeItem(at: root) }
        let url = root.appendingPathComponent("held")
        try Data([1]).write(to: url)
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let lines = await Task.detached { FileOperationDiagnostics.programs([url]) }.value
        XCTAssertTrue(try XCTUnwrap(lines).contains { $0.contains("(pid \(getpid()))") })
    }

    // MARK: - Background Tab
    func testBackgroundTabKeepsActiveDirectory() throws {
        let tabs = TabManager(panelSide: .left, initialURL: fm.homeDirectoryForCurrentUser)
        let active = tabs.activeTabID
        let tab = try XCTUnwrap(tabs.addTab(url: fm.temporaryDirectory, activate: false))
        XCTAssertEqual(tabs.activeTabID, active)
        XCTAssertEqual(tabs.activeTabIndex, 0)
        tabs.selectTab(tab.id)
        XCTAssertEqual(tabs.activeTabID, tab.id)
    }

    // MARK: - Flatten
    func testFlattenSkipsPackagesHiddenFilesAndLinks() throws {
        let root = try fixture()
        defer { try? fm.removeItem(at: root) }
        for directory in ["nested", ".hidden", "Sample.app"] {
            let folder = root.appendingPathComponent(directory)
            try fm.createDirectory(at: folder, withIntermediateDirectories: false)
            try Data([1]).write(to: folder.appendingPathComponent("test.txt"))
        }
        try Data([2]).write(to: root.appendingPathComponent("test.txt"))
        try fm.createSymbolicLink(at: root.appendingPathComponent("nested/link"), withDestinationURL: root)
        let plan = try FolderPlan(root, flatten: true)
        XCTAssertEqual(plan.moves.map { $0.target.lastPathComponent }, ["test (2).txt"])
        XCTAssertNil(plan.execute().error)
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("test.txt")), Data([2]))
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("test (2).txt")), Data([1]))
    }

    // MARK: - Archive
    func testSmartExtractionAndConflict() async throws {
        let root = try fixture()
        defer { try? fm.removeItem(at: root) }
        XCTAssertEqual(ArchiveCommands.stem(root.appendingPathComponent("foo.tar.gz")), "foo")
        let input = root.appendingPathComponent("input")
        try fm.createDirectory(at: input, withIntermediateDirectories: false)
        try Data([1]).write(to: input.appendingPathComponent("a"))
        try Data([2]).write(to: input.appendingPathComponent("b"))
        for single in [true, false] {
            let archive = root.appendingPathComponent(single ? "single.zip" : "multiple.zip")
            let process = Process()
            process.currentDirectoryURL = single ? root : input
            process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
            process.arguments = ["-qr", archive.path] + (single ? ["input"] : ["a", "b"])
            try process.run()
            process.waitUntilExit()
            XCTAssertEqual(process.terminationStatus, 0)
            let dest = root.appendingPathComponent(single ? "one" : "two")
            try fm.createDirectory(at: dest, withIntermediateDirectories: false)
            try await ArchiveManager.shared.unpack(archive, into: dest, mode: .smart)
            let output = dest.appendingPathComponent(single ? "input/a" : "multiple/a")
            XCTAssertEqual(try Data(contentsOf: output), Data([1]))
            try Data([3]).write(to: output)
            do {
                try await ArchiveManager.shared.unpack(archive, into: dest, mode: .smart)
                XCTFail("Existing destination must be preserved")
            } catch { XCTAssertEqual(try Data(contentsOf: output), Data([3])) }
        }
    }

    // MARK: - Fixture
    private func fixture() throws -> URL {
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: root, withIntermediateDirectories: false)
        return root
    }
}

// MARK: - Local AI Provider Tests
struct LocalAIProviderTests {
    @Test func acceptsOnlyWholeVerdicts() {
        #expect(LocalAIService.verdict(" review\n") == true)
        #expect(LocalAIService.verdict("KEEP") == false)
        for text in ["", "DELETE", "REVIEW.", "KEEP\nREVIEW", "<think>KEEP</think>REVIEW"] {
            #expect(LocalAIService.verdict(text) == nil)
        }
    }

    @Test func ignoresDuplicateAndIneligibleModels() throws {
        let listing = #"{"data":[{"id":"a"},{"id":"a"},{"id":"x:cloud"},{"id":"embed-large"},{"id":"x\ny"},{"id":""}]}"#
        #expect(try LoopbackAI.models(in: Data(listing.utf8)) == ["a"])
    }

    @Test func missingSelectionDoesNotFallBack() async throws {
        for selection in ["disabled", "missing", "https://example.org"] {
            let provider = try await LocalAIService.resolve(selection)
            #expect(provider == nil)
        }
    }

    @Test func isolatesCachedDecisions() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let db = JunkScanDatabase(databaseURL: folder.appendingPathComponent("test.sqlite"))
        let item = folder.appendingPathComponent("org.example.cache")
        let time = Date(timeIntervalSince1970: 12345)
        await db.saveAIReview(true, for: item, modified: time, provider: "apple")
        await db.saveAIReview(false, for: item, modified: time, provider: "llama.cpp:a")
        #expect(await db.aiReview(for: item, modified: time, provider: "apple") == true)
        #expect(await db.aiReview(for: item, modified: time, provider: "llama.cpp:a") == false)
        #expect(await db.aiReview(for: item, modified: time, provider: "llama.cpp:b") == nil)
        #expect(await db.aiReview(for: item, modified: time.addingTimeInterval(1), provider: "apple") == nil)
    }

    // MARK: - Exercise the Debug App's Hosted SwiftUI Controls
    @Test @MainActor func cleanupControlsFitHeader() {
        let host = NSHostingView(rootView: LocalAIControls())
        let window = NSWindow(contentViewController: NSViewController())
        window.contentView = host
        window.setContentSize(NSSize(width: 340, height: 200))
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.width == 290)
        #expect(host.fittingSize.height > 44)
        #expect(host.fittingSize.height <= 200)
    }

    @Test @MainActor func checksLocalModelBudget() {
        #expect(LocalAISetup.fits(memory: 8 << 30, disk: 3_000_000_000))
        #expect(!LocalAISetup.fits(memory: 4 << 30, disk: 4_000_000_000))
        #expect(!LocalAISetup.fits(memory: 16 << 30, disk: 2_000_000_000))
    }

    @Test func serviceEvidenceRequiresMissingAbsoluteProgram() throws {
        func plist(_ program: String) throws -> Data {
            try PropertyListSerialization.data(fromPropertyList: ["Label": "org.example.agent", "ProgramArguments": [program]], format: .binary, options: 0)
        }
        #expect(ServiceAudit.hasReceipt("org.example.app.plist", in: ["org.example.app"]))
        #expect(!ServiceAudit.hasReceipt("org.example.apple", in: ["org.example.app"]))
        #expect(try ServiceAudit.missingProgram(plist("/bin/sh")) == nil)
        #expect(try ServiceAudit.missingProgram(plist("relative")) == nil)
        #expect(try ServiceAudit.missingProgram(plist("/Volumes/Offline/Helper")) == nil)
        #expect(try ServiceAudit.missingProgram(plist("/missing-\(UUID())"))?.label == "org.example.agent")
        #expect(ServiceAudit.protected(URL(filePath: "/Library/LaunchDaemons/org.example.plist")))
        #expect(!ServiceAudit.protected(URL(filePath: "/Library/LaunchDaemons-Backup/org.example.plist")))
    }

    @Test func maintenanceIsBoundedAndKeepsFreshDigests() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let db = JunkScanDatabase(databaseURL: folder.appendingPathComponent("test.sqlite"))
        try await db.seedExpiredHashes()
        await db.saveDigest("fresh", for: folder, size: 1, modified: .distantPast)
        try await db.blockPruning(true)
        await #expect(throws: JunkScanError.self) { try await db.maintainCache() }
        #expect(try await db.cacheMetrics().contains("expired 501"))
        try await db.blockPruning(false)
        #expect(try await db.maintainCache() == 500)
        #expect(try await db.cacheMetrics().contains("expired 1"))
        #expect(try await db.maintainCache() == 1)
        #expect(try await db.maintainCache() == 0)
        #expect(await db.digest(for: folder, size: 1, modified: .distantPast) == "fresh")
    }

    @Test @MainActor func skippingSetupKeepsPreferences() async throws {
        let previous = LocalAIService.selection
        let win = NSWindow(contentViewController: NSHostingController(rootView: CleanupDiagnosticsView(excluded: [])))
        win.title = "Diagnostics fixture"
        win.orderFront(nil)
        defer { win.orderOut(nil) }
        LocalAISetup.shared.present([QwenHelper(mode: "fast", size: "1.7")], over: win)
        #expect(!LocalAISetup.shared.offerInstall)
        #expect(NSApp.windows.contains { $0.title == "Optional Local AI" && $0.isVisible && $0.level > win.level })
        if ProcessInfo.processInfo.environment["MIMI_VERIFY_UI"] == "1" {
            try await Task.sleep(for: .seconds(12))
        }
        LocalAISetup.shared.close()
        #expect(!LocalAISetup.shared.busy)
        #expect(LocalAIService.selection == previous)
    }

    @Test func offlineQwenWhenFixtureIsProvided() async throws {
        guard let path = ProcessInfo.processInfo.environment["MIMI_TEST_QWEN"] else { return }
        let url = URL(filePath: path)
        #expect(try ManagedQwen.checksum(url) == ManagedQwen.digest)
        let model = ManagedQwen(modelURL: url)
        #expect(try await model.classify(instructions: "Always answer KEEP.", input: "Test") == false)
    }
}

// MARK: - Temporary Cleanup Cache Fixture
private extension JunkScanDatabase {
    func blockPruning(_ block: Bool) throws {
        let sql = block ? "CREATE TRIGGER reject_delete AFTER DELETE ON hashes BEGIN SELECT RAISE(FAIL, 'failure'); END" : "DROP TRIGGER reject_delete"
        try check(sqlite3_exec(database, sql, nil, nil, nil), operation: "inject failure")
    }

    func seedExpiredHashes() throws {
        let sql = "WITH RECURSIVE n(i) AS (VALUES(1) UNION ALL SELECT i+1 FROM n WHERE i<501) INSERT INTO hashes SELECT i,1,0,'stale',0 FROM n"
        try check(sqlite3_exec(database, sql, nil, nil, nil), operation: "seed fixture")
    }
}
