import Foundation
import XCTest
@testable import MiMiNavigator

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
}
