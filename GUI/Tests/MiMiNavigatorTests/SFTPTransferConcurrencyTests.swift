// SFTPTransferConcurrencyTests.swift
// MiMiNavigatorTests
//
// Description: Tests for the bounded-parallelism primitives used by recursive
//   SFTP transfers — semaphore permit bound, permit handoff, progress fractions.

import AppKit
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

// MARK: - Progress Operation Gate Tests

@MainActor
final class ProgressOperationGateTests: XCTestCase {
    private func resetForegroundPanel() {
        let panel = ProgressPanel.shared
        panel.finish(success: false, message: nil, autoClose: false)
        panel.hide()
    }

    // MARK: - Rejection and Reuse

    func testSecondForegroundOperationIsRejectedAndLeaseReusable() throws {
        let gate = ProgressOperationGate.shared
        resetForegroundPanel()
        XCTAssertFalse(gate.isActive)
        do {
            let first = try XCTUnwrap(gate.acquire("copy", reportsRejection: false))
            defer { gate.release(first) }
            XCTAssertTrue(gate.isActive)
            XCTAssertEqual(gate.activeOperation, "copy")
            XCTAssertNil(gate.acquire("delete"))
            let title = String(localized: "Operation already in progress", comment: "Progress operation gate banner title")
            let message = ProgressOperationError.alreadyInProgress("copy").localizedDescription
            XCTAssertTrue(InAppNoticeCenter.shared.history.contains { $0.title == title && $0.message == message })
        }
        XCTAssertFalse(gate.isActive)
        let next = try XCTUnwrap(gate.acquire("delete", reportsRejection: false))
        defer { gate.release(next) }
        XCTAssertEqual(gate.activeOperation, "delete")
    }

    // MARK: - Background Independence

    func testBackgroundPanelBypassesForegroundGate() async throws {
        let gate = ProgressOperationGate.shared
        resetForegroundPanel()
        let foreground = try XCTUnwrap(gate.acquire("copy", reportsRejection: false))
        defer { gate.release(foreground) }
        await ProgressPanel.$background.withValue(ProgressPanel(isBackground: true)) {
            let background = gate.acquire("delete", reportsRejection: false)
            XCTAssertNotNil(background)
            XCTAssertFalse(gate.isActive)
            if let background { gate.release(background) }
        }
        XCTAssertTrue(gate.isActive)
        XCTAssertEqual(gate.activeOperation, "copy")
    }

    // MARK: - Copy Panel Preservation

    func testRejectedDeletePreservesActiveCopyPanel() async throws {
        let gate = ProgressOperationGate.shared
        resetForegroundPanel()
        let lease = try XCTUnwrap(gate.acquire("copy", reportsRejection: false))
        let panel = ProgressPanel.shared
        defer {
            panel.finish(success: false, message: nil, autoClose: false)
            panel.hide()
            gate.release(lease)
        }
        panel.show(icon: "doc.on.doc", title: "Copying...", status: "30114 of 34357 files", operationKey: "copy-regression")
        panel.appendLog("original-line")
        let presentationID = panel.presentationID
        let title = try XCTUnwrap(panel.titleLabel?.stringValue)
        let status = try XCTUnwrap(panel.statusLabel?.stringValue)
        let lineCount = panel.lineCount
        do {
            _ = try await FileOpsEngine.shared.delete(items: [])
            XCTFail("Delete must be rejected while copy owns the foreground panel")
        } catch {
            XCTAssertTrue(error is ProgressOperationError)
        }
        panel.hideIfFinished()
        XCTAssertEqual(panel.presentationID, presentationID)
        XCTAssertEqual(panel.titleLabel?.stringValue, title)
        XCTAssertEqual(panel.statusLabel?.stringValue, status)
        XCTAssertEqual(panel.lineCount, lineCount)
        XCTAssertTrue(panel.hasActiveOperation)
        XCTAssertFalse(panel.isFinished)
        XCTAssertTrue(panel.isVisible)
        XCTAssertEqual(gate.activeOperation, "copy")
    }

    // MARK: - Error Release

    func testGateReleasesAfterOperationError() async throws {
        let gate = ProgressOperationGate.shared
        resetForegroundPanel()
        do {
            _ = try await FileOpsService.shared.deleteFiles([AppLogger.tmpLogFileURL])
            XCTFail("Protected log deletion must fail")
        } catch {
            XCTAssertFalse(error is ProgressOperationError)
        }
        XCTAssertFalse(gate.isActive)
        let lease = try XCTUnwrap(gate.acquire("copy", reportsRejection: false))
        gate.release(lease)
        XCTAssertFalse(gate.isActive)
    }

    // MARK: - Cancellation State

    func testForegroundCancelClearsPanelActivity() throws {
        let gate = ProgressOperationGate.shared
        resetForegroundPanel()
        do {
            let lease = try XCTUnwrap(gate.acquire("copy", reportsRejection: false))
            defer { gate.release(lease) }
            let panel = ProgressPanel.shared
            defer { panel.hide() }
            panel.show(title: "Copying...", status: "Running", operationKey: "cancel-regression")
            panel.actionButtonTapped()
            XCTAssertTrue(panel.isFinished)
            XCTAssertFalse(panel.hasActiveOperation)
            XCTAssertTrue(gate.isActive)
        }
        XCTAssertFalse(gate.isActive)
    }

    // MARK: - Successful Engine Operation

    func testEngineCopyReleasesGateAfterSuccess() async throws {
        let gate = ProgressOperationGate.shared
        resetForegroundPanel()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let sourceDirectory = root.appendingPathComponent("source", isDirectory: true)
        let destination = root.appendingPathComponent("destination", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
        let source = sourceDirectory.appendingPathComponent("payload.txt")
        try Data("gate".utf8).write(to: source)
        defer {
            try? FileManager.default.removeItem(at: root)
            ProgressPanel.shared.hide()
        }
        let progress = try await FileOpsEngine.shared.copy(items: [source], to: destination)
        XCTAssertTrue(progress.errors.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: destination.appendingPathComponent(source.lastPathComponent).path))
        XCTAssertFalse(gate.isActive)
    }
}

// MARK: - Progress Reporting Tests

@MainActor
final class ProgressReportingTests: XCTestCase {
    private func makeProgress() -> FileOpProgress {
        FileOpProgress(totalFiles: 0, totalBytes: 0, type: .copy, destination: nil)
    }

    // MARK: - Discovery Totals

    func testDiscoverySeedIsNotDoubleCountedAndStatusLabelsEstimate() {
        let progress = makeProgress()
        let megabyte: Int64 = 1024 * 1024
        progress.beginDiscovery(files: 0, bytes: 0, directoryEstimateBytes: 300 * megabyte, directoryEstimatesAreRecursive: true)
        progress.addDiscovered(files: 1, bytes: 200 * megabyte)
        progress.fileCompleted(name: "a", success: true)
        progress.add(bytes: 500)
        XCTAssertEqual(progress.totalBytes, 200 * megabyte)
        XCTAssertEqual(progress.effectiveTotalBytes, 300 * megabyte)
        let estimated = progress.informativeStatusText(eta: nil)
        XCTAssertTrue(estimated.contains("≈"))
        XCTAssertTrue(estimated.contains("cached"))
        progress.addDiscovered(files: 1, bytes: 100 * megabyte)
        progress.finishDiscovery()
        XCTAssertEqual(progress.totalBytes, 300 * megabyte)
        XCTAssertEqual(progress.effectiveTotalBytes, 300 * megabyte)
        XCTAssertFalse(progress.informativeStatusText(eta: nil).contains("cached"))
    }

    func testDisplayedFractionFollowsTotalRevision() {
        let progress = makeProgress()
        progress.usesProgressPanel = true
        progress.setTotals(files: 2, bytes: 0)
        progress.beginDiscovery(files: 0, bytes: 0, directoryEstimateBytes: 1000, directoryEstimatesAreRecursive: true)
        progress.add(bytes: 500)
        progress.updateProgressDisplay(eta: nil)
        XCTAssertEqual(progress.displayedFraction, 0.5, accuracy: 0.001)
        progress.addDiscovered(files: 1, bytes: 3000)
        progress.updateProgressDisplay(eta: nil)
        XCTAssertEqual(progress.effectiveTotalBytes, 3000)
        XCTAssertEqual(progress.displayedFraction, 1.0 / 6, accuracy: 0.001)
        progress.finishDiscovery()
    }

    // MARK: - Existing Cache Probe

    func testProbeReadsExistingDirectoryCache() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let source = root.appendingPathComponent("source", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try Data("hello".utf8).write(to: source.appendingPathComponent("a.txt"))
        defer { try? FileManager.default.removeItem(at: root) }
        let sized = await DirectorySizeService.shared.requestSizeResult(for: source)
        XCTAssertEqual(sized.size, 5)
        let probe = await FileOpsEngine.shared.probeItems([source], known: nil)
        XCTAssertEqual(probe.knownDirectoryBytes, 5)
        XCTAssertTrue(probe.directoryEstimatesAreRecursive)
    }

    // MARK: - Single-Pass With Known Estimate

    func testSinglePassWithKnownEstimateKeepsActualFinalTotal() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let source = root.appendingPathComponent("source", isDirectory: true)
        let destination = root.appendingPathComponent("destination", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
        try Data("hello".utf8).write(to: source.appendingPathComponent("a.txt"))
        defer { try? FileManager.default.removeItem(at: root) }
        let known = [source: KnownItemInfo(size: 0, isDirectory: true, directorySize: 1_000_000, directorySizeIsExact: true)]
        let probe = await FileOpsEngine.shared.probeItems([source], known: known)
        XCTAssertEqual(probe.knownDirectoryBytes, 1_000_000)
        let progress = FileOpProgress(totalFiles: 0, totalBytes: 0, type: .copy, destination: destination)
        try await FileOpsEngine.shared.executeSinglePass(items: [source], destination: destination, operation: .copy, progress: progress, probe: probe)
        XCTAssertEqual(progress.totalBytes, 5)
        XCTAssertEqual(progress.effectiveTotalBytes, 5)
        XCTAssertEqual(progress.processedBytes, 5)
        XCTAssertFalse(progress.isDiscovering)
        XCTAssertEqual(try? Data(contentsOf: destination.appendingPathComponent("source/a.txt")), Data("hello".utf8))
    }

    // MARK: - Nominal Rate

    func testNominalRateIsLabeled() {
        let progress = FileOpProgress(totalFiles: 1, totalBytes: 1024 * 1024 * 1024, type: .copy, destination: nil)
        XCTAssertNotNil(progress.computeETA(now: Date()))
        XCTAssertFalse(progress.rateIsMeasured)
        XCTAssertTrue(progress.speedText.contains("nominal"))
    }

    // MARK: - Gradient Control

    func testGradientProgressBarStateAndRendering() throws {
        let bar = GradientProgressBar(frame: NSRect(x: 0, y: 0, width: 320, height: 52))
        bar.setProgress(0.6, detail: "60%")
        XCTAssertEqual(bar.fraction, 0.6)
        XCTAssertEqual(bar.detailText, "60%")
        XCTAssertEqual(GradientProgressBar.gradientColors.count, 4)
        bar.setIndeterminate("Working…")
        XCTAssertTrue(bar.isIndeterminate)
        let fill = bar.subviews.last?.layer?.sublayers?.first
        bar.layoutSubtreeIfNeeded()
        let firstAnimation = fill?.animation(forKey: "indeterminate")
        bar.layoutSubtreeIfNeeded()
        XCTAssertNotNil(firstAnimation)
        XCTAssertTrue(firstAnimation === fill?.animation(forKey: "indeterminate"))
        bar.stopAnimating()
        XCTAssertFalse(bar.isIndeterminate)
        bar.setProgress(1.4, detail: "100%")
        XCTAssertEqual(bar.fraction, 1)
        bar.setProgress(0.6, detail: "60%")
        bar.layoutSubtreeIfNeeded()
        bar.displayIfNeeded()
        let bitmap = try XCTUnwrap(bar.bitmapImageRepForCachingDisplay(in: bar.bounds))
        bar.cacheDisplay(in: bar.bounds, to: bitmap)
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        XCTAssertGreaterThan(png.count, 1000)
    }
}
