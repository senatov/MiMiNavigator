import Foundation
import XCTest
@testable import MiMiNavigator

// MARK: - Test Completion Flag
/// MainActor-only completion flag for bounding unstructured copy tasks in tests.
@MainActor
private final class TestCompletionFlag {
    var finished = false
}

// MARK: - FileOps Single-Pass Tests
/// Functional tests for the hybrid copy engine: top-level probe, file-only plans
/// and the single-pass walk+copy used when directories are selected.
@MainActor
final class FileOpsSinglePassTests: XCTestCase {

    private var root: URL!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SinglePassTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    // MARK: - Fixtures

    /// src/a.txt (5 B), src/sub/b.bin (2048 B), src/sub/deep/c.txt (4 B)
    private func makeTree() throws -> URL {
        let src = root.appendingPathComponent("src", isDirectory: true)
        try FileManager.default.createDirectory(
            at: src.appendingPathComponent("sub/deep", isDirectory: true),
            withIntermediateDirectories: true)
        try Data("hello".utf8).write(to: src.appendingPathComponent("a.txt"))
        try Data(repeating: 0x42, count: 2048).write(to: src.appendingPathComponent("sub/b.bin"))
        try Data("deep".utf8).write(to: src.appendingPathComponent("sub/deep/c.txt"))
        return src
    }

    // MARK: - Probe

    func testProbePlainFilesSkipsTreeWalk() async throws {
        let src = try makeTree()
        let files = [src.appendingPathComponent("a.txt"), src.appendingPathComponent("sub/b.bin")]
        let probe = await FileOpsEngine.shared.probeItems(files, known: nil)
        XCTAssertFalse(probe.hasDirectories)
        XCTAssertEqual(probe.knownFileBytes, 5 + 2048)
        XCTAssertEqual(probe.entries.count, 2)
    }

    func testProbeDetectsDirectories() async throws {
        let src = try makeTree()
        let probe = await FileOpsEngine.shared.probeItems([src], known: nil)
        XCTAssertTrue(probe.hasDirectories)
        XCTAssertEqual(probe.knownFileBytes, 0)
    }

    func testProbePrefersKnownInfoWithoutStat() async throws {
        let src = try makeTree()
        let file = src.appendingPathComponent("a.txt")
        let known = [file: KnownItemInfo(size: 999, isDirectory: false)]
        let probe = await FileOpsEngine.shared.probeItems([file], known: known)
        XCTAssertEqual(probe.knownFileBytes, 999)
        XCTAssertFalse(probe.hasDirectories)
    }

    // MARK: - File-Only Plan

    func testFileOnlyPlanBuildsManifestFromProbe() async throws {
        let src = try makeTree()
        let files = [src.appendingPathComponent("a.txt"), src.appendingPathComponent("sub/b.bin")]
        let probe = await FileOpsEngine.shared.probeItems(files, known: nil)
        let plan = FileOpsEngine.shared.buildFileOnlyPlan(
            items: files, destination: root.appendingPathComponent("dst"), probe: probe)
        XCTAssertEqual(plan.totalBytes, 5 + 2048)
        XCTAssertEqual(plan.fileCount, 2)
        XCTAssertEqual(plan.flatList.count, 2)
        XCTAssertTrue(plan.flatList.allSatisfy { !$0.isDirectory })
    }

    // MARK: - Single-Pass Copy

    func testSinglePassCopiesDirectoryTree() async throws {
        let src = try makeTree()
        let dst = root.appendingPathComponent("dst", isDirectory: true)
        let progress = FileOpProgress(totalFiles: 0, totalBytes: 0, type: .copy, destination: dst)
        let probe = await FileOpsEngine.shared.probeItems([src], known: nil)

        try await FileOpsEngine.shared.executeSinglePass(
            items: [src], destination: dst, operation: .copy, progress: progress, probe: probe)

        XCTAssertEqual(try? Data(contentsOf: dst.appendingPathComponent("src/a.txt")), Data("hello".utf8))
        XCTAssertEqual((try? Data(contentsOf: dst.appendingPathComponent("src/sub/b.bin"))).map(\.count), 2048)
        XCTAssertEqual(try? Data(contentsOf: dst.appendingPathComponent("src/sub/deep/c.txt")), Data("deep".utf8))
        // No flat duplicates from a recursive enumerator (regression guard).
        XCTAssertFalse(FileManager.default.fileExists(atPath: dst.appendingPathComponent("src/b.bin").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: dst.appendingPathComponent("src/c.txt").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: dst.appendingPathComponent("src/sub/c.txt").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: dst.appendingPathComponent("src/deep").path))
        // Copy leaves the source intact.
        XCTAssertTrue(FileManager.default.fileExists(atPath: src.appendingPathComponent("a.txt").path))
        // Dynamic totals discovered the whole tree: 3 leaf files, 2057 bytes.
        XCTAssertEqual(progress.totalFiles, 3)
        XCTAssertEqual(progress.totalBytes, 2057)
        XCTAssertEqual(progress.processedFiles, 3)
        XCTAssertEqual(progress.processedBytes, 2057)
        XCTAssertTrue(progress.errors.isEmpty)
    }

    func testSinglePassCopiesMixedSelection() async throws {
        let src = try makeTree()
        let loose = root.appendingPathComponent("loose.txt")
        try Data("loose".utf8).write(to: loose)
        let dst = root.appendingPathComponent("dst", isDirectory: true)
        try FileManager.default.createDirectory(at: dst, withIntermediateDirectories: true)
        let progress = FileOpProgress(totalFiles: 0, totalBytes: 0, type: .copy, destination: dst)
        let items = [src, loose]
        let probe = await FileOpsEngine.shared.probeItems(items, known: nil)

        try await FileOpsEngine.shared.executeSinglePass(
            items: items, destination: dst, operation: .copy, progress: progress, probe: probe)

        XCTAssertEqual(try? Data(contentsOf: dst.appendingPathComponent("loose.txt")), Data("loose".utf8))
        XCTAssertEqual(try? Data(contentsOf: dst.appendingPathComponent("src/sub/deep/c.txt")), Data("deep".utf8))
        XCTAssertEqual(progress.processedFiles, 4)
        XCTAssertTrue(progress.errors.isEmpty)
    }

    // MARK: - Single-Pass Move

    func testSinglePassMovesDirectoryTree() async throws {
        let src = try makeTree()
        let dst = root.appendingPathComponent("dst", isDirectory: true)
        let progress = FileOpProgress(totalFiles: 0, totalBytes: 0, type: .move, destination: dst)
        let probe = await FileOpsEngine.shared.probeItems([src], known: nil)

        try await FileOpsEngine.shared.executeSinglePass(
            items: [src], destination: dst, operation: .move, progress: progress, probe: probe)

        XCTAssertEqual(try? Data(contentsOf: dst.appendingPathComponent("src/a.txt")), Data("hello".utf8))
        XCTAssertEqual(try? Data(contentsOf: dst.appendingPathComponent("src/sub/deep/c.txt")), Data("deep".utf8))
        // Move removes the source tree post-order, without flat duplicates.
        XCTAssertFalse(FileManager.default.fileExists(atPath: src.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: dst.appendingPathComponent("src/b.bin").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: dst.appendingPathComponent("src/deep").path))
        XCTAssertEqual(progress.processedFiles, 3)
        XCTAssertTrue(progress.errors.isEmpty)
    }

    // MARK: - Cancellation

    func testSinglePassHonorsCancellation() async throws {
        let src = try makeTree()
        let dst = root.appendingPathComponent("dst", isDirectory: true)
        let progress = FileOpProgress(totalFiles: 0, totalBytes: 0, type: .copy, destination: dst)
        progress.cancel()
        let probe = await FileOpsEngine.shared.probeItems([src], known: nil)

        try await FileOpsEngine.shared.executeSinglePass(
            items: [src], destination: dst, operation: .copy, progress: progress, probe: probe)

        XCTAssertFalse(FileManager.default.fileExists(atPath: dst.appendingPathComponent("src/a.txt").path))
        XCTAssertEqual(progress.processedFiles, 0)
    }

    // MARK: - Large File Stream Path

    func testSinglePassCopiesLargeFile() async throws {
        let src = root.appendingPathComponent("large-src", isDirectory: true)
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        let big = src.appendingPathComponent("big.bin")
        let size = FileOpStrategy.largeFileThreshold + 1024
        try Data(repeating: 0x77, count: Int(size)).write(to: big)
        let dst = root.appendingPathComponent("dst", isDirectory: true)
        let progress = FileOpProgress(totalFiles: 0, totalBytes: 0, type: .copy, destination: dst)
        let probe = await FileOpsEngine.shared.probeItems([src], known: nil)

        try await FileOpsEngine.shared.executeSinglePass(
            items: [src], destination: dst, operation: .copy, progress: progress, probe: probe)

        let copied = dst.appendingPathComponent("large-src/big.bin")
        XCTAssertTrue(FileManager.default.fileExists(atPath: copied.path))
        let attrs = try? FileManager.default.attributesOfItem(atPath: copied.path)
        XCTAssertEqual((attrs?[.size] as? NSNumber)?.int64Value, size)
        XCTAssertEqual(progress.processedBytes, size)
        XCTAssertTrue(progress.errors.isEmpty)
    }

    // MARK: - Pipeline: Deep Move Removal Cascade

    func testSinglePassMovesDeepTreeRemovesAllSources() async throws {
        let src = root.appendingPathComponent("deep-src", isDirectory: true)
        try FileManager.default.createDirectory(
            at: src.appendingPathComponent("l1/l2/l3", isDirectory: true),
            withIntermediateDirectories: true)
        try Data("a".utf8).write(to: src.appendingPathComponent("top.txt"))
        try Data("b".utf8).write(to: src.appendingPathComponent("l1/mid.txt"))
        try Data("c".utf8).write(to: src.appendingPathComponent("l1/l2/low.txt"))
        try Data("d".utf8).write(to: src.appendingPathComponent("l1/l2/l3/bottom.txt"))
        let dst = root.appendingPathComponent("dst", isDirectory: true)
        let progress = FileOpProgress(totalFiles: 0, totalBytes: 0, type: .move, destination: dst)
        let probe = await FileOpsEngine.shared.probeItems([src], known: nil)
        try await FileOpsEngine.shared.executeSinglePass(
            items: [src], destination: dst, operation: .move, progress: progress, probe: probe)
        XCTAssertEqual(
            try? Data(contentsOf: dst.appendingPathComponent("deep-src/l1/l2/l3/bottom.txt")),
            Data("d".utf8))
        XCTAssertFalse(FileManager.default.fileExists(atPath: src.path))
        XCTAssertEqual(progress.processedFiles, 4)
        XCTAssertTrue(progress.errors.isEmpty)
    }

    // MARK: - Pipeline: Look-Ahead Backlog Bound

    func testSinglePassCopiesManyFilesThroughBoundedBacklog() async throws {
        let src = root.appendingPathComponent("many-src", isDirectory: true)
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        let count = 5000
        for i in 0..<count {
            try Data([UInt8(i % 251)]).write(to: src.appendingPathComponent("f\(i).bin"))
        }
        let dst = root.appendingPathComponent("dst", isDirectory: true)
        let progress = FileOpProgress(totalFiles: 0, totalBytes: 0, type: .copy, destination: dst)
        let probe = await FileOpsEngine.shared.probeItems([src], known: nil)
        try await FileOpsEngine.shared.executeSinglePass(
            items: [src], destination: dst, operation: .copy, progress: progress, probe: probe)
        XCTAssertEqual(progress.processedFiles, count)
        XCTAssertEqual(progress.totalFiles, count)
        XCTAssertTrue(progress.errors.isEmpty)
        let copied = try FileManager.default.contentsOfDirectory(
            atPath: dst.appendingPathComponent("many-src").path)
        XCTAssertEqual(copied.count, count)
    }

    // MARK: - Pipeline: Mid-Operation Cancellation

    func testSinglePassMidOperationCancellationDoesNotHang() async throws {
        let src = root.appendingPathComponent("cancel-src", isDirectory: true)
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        for i in 0..<300 {
            try Data(repeating: 0x55, count: 4096).write(to: src.appendingPathComponent("f\(i).bin"))
        }
        let dst = root.appendingPathComponent("dst", isDirectory: true)
        let progress = FileOpProgress(totalFiles: 0, totalBytes: 0, type: .copy, destination: dst)
        let probe = await FileOpsEngine.shared.probeItems([src], known: nil)
        let flag = TestCompletionFlag()
        let copyTask = Task { @MainActor in
            try? await FileOpsEngine.shared.executeSinglePass(
                items: [src], destination: dst, operation: .copy, progress: progress, probe: probe)
            flag.finished = true
        }
        // Cancel once copying has actually started, then bound the wait.
        var waited = 0
        while progress.processedFiles == 0 && waited < 100 {
            try await Task.sleep(for: .milliseconds(50))
            waited += 1
        }
        progress.cancel()
        waited = 0
        while !flag.finished && waited < 400 {
            try await Task.sleep(for: .milliseconds(50))
            waited += 1
        }
        XCTAssertTrue(flag.finished, "pipeline deadlocked on mid-operation cancel")
        XCTAssertTrue(progress.isCancelled)
        XCTAssertLessThanOrEqual(progress.processedFiles, 300)
        if flag.finished { await copyTask.value }
    }

    // MARK: - Immutable Flag Handling

    func testClearImmutableFlagRemovesUchg() async throws {
        let file = root.appendingPathComponent("locked.txt")
        try Data("x".utf8).write(to: file)
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: file.path)
        let before = try? FileManager.default.attributesOfItem(atPath: file.path)
        XCTAssertEqual((before?[.immutable] as? NSNumber)?.boolValue, true)
        FileOpsEngine.clearImmutableFlag(at: file)
        let after = try? FileManager.default.attributesOfItem(atPath: file.path)
        XCTAssertEqual((after?[.immutable] as? NSNumber)?.boolValue ?? true, false)
        try FileManager.default.removeItem(at: file)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testReplaceRetriesAfterClearingImmutableFlag() async throws {
        let src = root.appendingPathComponent("src", isDirectory: true)
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        let sourceFile = src.appendingPathComponent("f.txt")
        try Data("new".utf8).write(to: sourceFile)
        let dst = root.appendingPathComponent("dst", isDirectory: true)
        try FileManager.default.createDirectory(at: dst, withIntermediateDirectories: true)
        let existing = dst.appendingPathComponent("f.txt")
        try Data("old".utf8).write(to: existing)
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: existing.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: existing.path) }
        FileOpsEngine.shared.conflictHandler = { _, _ in BatchConflictDecision(resolution: .replace, applyToAll: true) }
        defer { FileOpsEngine.shared.conflictHandler = nil }
        let progress = FileOpProgress(totalFiles: 0, totalBytes: 0, type: .copy, destination: dst)
        let probe = await FileOpsEngine.shared.probeItems([sourceFile], known: nil)
        try await FileOpsEngine.shared.executeSinglePass(
            items: [sourceFile], destination: dst, operation: .copy, progress: progress, probe: probe)
        XCTAssertEqual(try? Data(contentsOf: existing), Data("new".utf8))
        let attrs = try? FileManager.default.attributesOfItem(atPath: existing.path)
        XCTAssertEqual((attrs?[.immutable] as? NSNumber)?.boolValue ?? true, false)
        XCTAssertTrue(progress.errors.isEmpty)
    }

    func testCopyFromReadOnlyVolumeDoesNotPropagateImmutableFlag() async throws {
        // Marker file holds the source directory path; absent on other machines.
        let marker = URL(fileURLWithPath: "/tmp/mimi_readonly_test_src")
        guard let srcDir = try? String(contentsOf: marker, encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines),
              !srcDir.isEmpty else {
            throw XCTSkip("create /tmp/mimi_readonly_test_src with a directory on a read-only volume")
        }
        let src = URL(fileURLWithPath: srcDir, isDirectory: true)
        guard let vals = try? src.resourceValues(forKeys: [.volumeIsReadOnlyKey]), vals.volumeIsReadOnly == true else {
            throw XCTSkip("source volume is not read-only")
        }
        let items = (try? FileManager.default.contentsOfDirectory(
            at: src, includingPropertiesForKeys: nil)) ?? []
        // Pick an item that actually carries the immutable flag.
        guard let first = items.first(where: { item in
            let attrs = try? FileManager.default.attributesOfItem(atPath: item.path)
            return (attrs?[.immutable] as? NSNumber)?.boolValue == true
        }) else {
            throw XCTSkip("no immutable item in source directory")
        }
        let dst = root.appendingPathComponent("dst", isDirectory: true)
        try FileManager.default.createDirectory(at: dst, withIntermediateDirectories: true)
        let progress = FileOpProgress(totalFiles: 0, totalBytes: 0, type: .copy, destination: dst)
        let probe = await FileOpsEngine.shared.probeItems([first], known: nil)
        try await FileOpsEngine.shared.executeSinglePass(
            items: [first], destination: dst, operation: .copy, progress: progress, probe: probe)
        let copied = dst.appendingPathComponent(first.lastPathComponent)
        XCTAssertTrue(FileManager.default.fileExists(atPath: copied.path))
        let attrs = try? FileManager.default.attributesOfItem(atPath: copied.path)
        XCTAssertEqual(
            (attrs?[.immutable] as? NSNumber)?.boolValue ?? true, false,
            "immutable flag must not propagate from a read-only volume")
    }

    // MARK: - Read-Only Destination

    func testCopyToReadOnlyDestinationFailsFast() async throws {
        let marker = URL(fileURLWithPath: "/tmp/mimi_readonly_test_src")
        guard let srcDir = try? String(contentsOf: marker, encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines),
              !srcDir.isEmpty else {
            throw XCTSkip("create /tmp/mimi_readonly_test_src with a directory on a read-only volume")
        }
        let readOnlyDest = URL(fileURLWithPath: srcDir, isDirectory: true)
        guard let vals = try? readOnlyDest.resourceValues(forKeys: [.volumeIsReadOnlyKey]),
              vals.volumeIsReadOnly == true else {
            throw XCTSkip("marker volume is not read-only")
        }
        let sourceFile = root.appendingPathComponent("f.txt")
        try Data("data".utf8).write(to: sourceFile)
        let progress = try await FileOpsEngine.shared.copy(items: [sourceFile], to: readOnlyDest)
        XCTAssertEqual(progress.errors.count, 1)
        XCTAssertTrue(progress.errors[0].error.contains("read-only"))
    }

    // MARK: - Batch Error Isolation

    func testBatchContinuesAfterConflictResolutionFailure() async throws {
        let src = root.appendingPathComponent("src", isDirectory: true)
        let srcA = src.appendingPathComponent("dirA", isDirectory: true)
        let srcB = src.appendingPathComponent("dirB", isDirectory: true)
        try FileManager.default.createDirectory(at: srcA, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: srcB, withIntermediateDirectories: true)
        try Data("newA".utf8).write(to: srcA.appendingPathComponent("f.txt"))
        try Data("newB".utf8).write(to: srcB.appendingPathComponent("f.txt"))
        let dst = root.appendingPathComponent("dst", isDirectory: true)
        let dstA = dst.appendingPathComponent("dirA", isDirectory: true)
        let dstB = dst.appendingPathComponent("dirB", isDirectory: true)
        try FileManager.default.createDirectory(at: dstA, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dstB, withIntermediateDirectories: true)
        try Data("oldA".utf8).write(to: dstA.appendingPathComponent("f.txt"))
        // dstA stays non-writable so replacing its existing file always fails.
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: dstA.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dstA.path) }
        FileOpsEngine.shared.conflictHandler = { _, _ in BatchConflictDecision(resolution: .replace, applyToAll: true) }
        defer { FileOpsEngine.shared.conflictHandler = nil }
        let progress = FileOpProgress(totalFiles: 0, totalBytes: 0, type: .copy, destination: dst)
        let probe = await FileOpsEngine.shared.probeItems([srcA, srcB], known: nil)
        try await FileOpsEngine.shared.executeSinglePass(
            items: [srcA, srcB], destination: dst, operation: .copy, progress: progress, probe: probe)
        // The failing item is recorded, but the rest of the batch still copies.
        XCTAssertEqual(try? Data(contentsOf: dstB.appendingPathComponent("f.txt")), Data("newB".utf8))
        XCTAssertEqual(try? Data(contentsOf: dstA.appendingPathComponent("f.txt")), Data("oldA".utf8))
        XCTAssertFalse(progress.errors.isEmpty)
    }
}
