import AppKit
import XCTest
@testable import MiMiNavigator

// MARK: - Panel History Sequence Tests
@MainActor
final class PanelHistorySequenceTests: XCTestCase {
    // MARK: - Chronological Back and Forward
    func testHistoryPreservesRepeatedVisitsAndForwardPath() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let first = root.appendingPathComponent("first", isDirectory: true)
        let second = root.appendingPathComponent("second", isDirectory: true)
        let third = root.appendingPathComponent("third", isDirectory: true)
        for directory in [first, second, third] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        defer { try? FileManager.default.removeItem(at: root) }
        let storageKey = "PanelNavigationHistory.sequence.\(UUID().uuidString)"
        defer { MiMiDefaults.shared.removeObject(forKey: storageKey) }
        let history = PanelNavigationHistory(panel: .left, storageKey: storageKey)
        for directory in [first, second, first, third] { history.navigateTo(directory) }
        XCTAssertEqual(history.goBack(), first)
        XCTAssertEqual(history.goBack(), second)
        XCTAssertEqual(history.goBack(), first)
        XCTAssertFalse(history.canGoBack)
        XCTAssertEqual(history.goForward(), second)
        history.navigateTo(second)
        XCTAssertEqual(history.goForward(), first)
        history.flush()
        let reloaded = PanelNavigationHistory(panel: .left, storageKey: storageKey)
        XCTAssertEqual(reloaded.currentPath, first)
        XCTAssertEqual(reloaded.goBack(), second)
    }
}

// MARK: - Remote Transfer Progress Tests
@MainActor
final class RemoteTransferProgressTests: XCTestCase {
    // MARK: - Show Progress for a Transfer Without Confirmation
    func testRemoteCopyShowsProgressEvenWhenLocalCopiesWouldOnlyRecordHistory() async {
        await ProgressPanel.runFileOperation(inBackground: false, historyOnly: true, requiresProgress: true, operation: .copy) {
            let panel = ProgressPanel.shared
            defer { panel.hide() }
            panel.showFileOp(title: "Uploading folder", itemCount: 1, destination: "/remote")
            panel.updateStatus("folder/nested/sample.bin")
            panel.updateProgress(0.5)
            XCTAssertTrue(panel.isVisible)
            XCTAssertEqual(panel.statusLabel?.stringValue, "folder/nested/sample.bin")
            XCTAssertEqual(panel.progressIndicator?.isHidden, false)
            XCTAssertEqual(panel.actionButton?.accessibilityLabel(), "Cancel operation")
            _ = panel.actionButton?.accessibilityPerformPress()
            XCTAssertTrue(panel.isCancelled)
            panel.finish(success: false, message: "Cancelled", autoClose: false)
        }
    }
}
