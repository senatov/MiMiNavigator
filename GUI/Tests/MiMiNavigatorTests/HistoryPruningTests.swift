import Foundation
import XCTest
@testable import MiMiNavigator

// MARK: - History Pruning Tests
@MainActor
final class HistoryPruningTests: XCTestCase {
    // MARK: - Panel History
    func testPanelHistorySkipsDeletedDirectoriesAndPreservesRemoteURLs() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let first = root.appendingPathComponent("first", isDirectory: true)
        let second = root.appendingPathComponent("second", isDirectory: true)
        let third = root.appendingPathComponent("third", isDirectory: true)
        for directory in [first, second, third] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        defer { try? FileManager.default.removeItem(at: root) }
        let storageKey = "PanelNavigationHistory.pruning.\(UUID().uuidString)"
        defer { MiMiDefaults.shared.removeObject(forKey: storageKey) }
        let remote = try XCTUnwrap(URL(string: "smb://user@example.test/share/"))
        let history = PanelNavigationHistory(panel: .left, storageKey: storageKey)
        for url in [first, second, third, remote] { history.navigateTo(url) }
        try FileManager.default.removeItem(at: second)
        XCTAssertEqual(history.goBack(), third)
        XCTAssertEqual(history.goBack(), first)
        XCTAssertEqual(history.goForward(), third)
        XCTAssertFalse(history.recentDirectories(limit: 10).contains(second))
        XCTAssertTrue(history.recentDirectories(limit: 10).contains(remote))
        XCTAssertFalse(history.jumpTo(second))
        history.flush()
        let reloaded = PanelNavigationHistory(panel: .left, storageKey: storageKey)
        XCTAssertFalse(reloaded.recentDirectories(limit: 10).contains(second))
        XCTAssertTrue(reloaded.recentDirectories(limit: 10).contains(remote))
    }

    func testPanelHistoryPrunesDeletedCurrentDirectory() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let first = root.appendingPathComponent("first", isDirectory: true)
        let current = root.appendingPathComponent("current", isDirectory: true)
        for directory in [first, current] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        defer { try? FileManager.default.removeItem(at: root) }
        let storageKey = "PanelNavigationHistory.current.\(UUID().uuidString)"
        defer { MiMiDefaults.shared.removeObject(forKey: storageKey) }
        let history = PanelNavigationHistory(panel: .right, storageKey: storageKey)
        history.navigateTo(first)
        history.navigateTo(current)
        try FileManager.default.removeItem(at: current)
        XCTAssertEqual(history.goBack(), first)
        XCTAssertFalse(history.recentDirectories(limit: 10).contains(current))
    }

    // MARK: - Selections History
    func testSelectionsHistorySkipsDeletedDirectoriesAndPreservesRemoteURLs() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let first = root.appendingPathComponent("first", isDirectory: true)
        let second = root.appendingPathComponent("second", isDirectory: true)
        for directory in [first, second] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        defer { try? FileManager.default.removeItem(at: root) }
        let fileURL = root.appendingPathComponent("selections.json")
        let remote = try XCTUnwrap(URL(string: "smb://user@example.test/share"))
        let history = SelectionsHistory(historyFileURL: fileURL)
        history.navigate(to: first)
        history.navigate(to: second)
        history.navigate(to: remote)
        try FileManager.default.removeItem(at: second)
        XCTAssertEqual(history.goBack(), first)
        XCTAssertEqual(history.goForward(), remote)
        let items = history.getRecentSelectionItems()
        XCTAssertFalse(items.contains { $0.url == second })
        XCTAssertTrue(items.contains { $0.url == remote })
        let reloaded = SelectionsHistory(historyFileURL: fileURL)
        XCTAssertFalse(reloaded.getRecentSelectionItems().contains { $0.url == second })
        XCTAssertTrue(reloaded.getRecentSelectionItems().contains { $0.url == remote })
    }

    func testSelectionsHistoryPrunesDeletedCurrentDirectory() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let first = root.appendingPathComponent("first", isDirectory: true)
        let current = root.appendingPathComponent("current", isDirectory: true)
        for directory in [first, current] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        defer { try? FileManager.default.removeItem(at: root) }
        let history = SelectionsHistory(historyFileURL: root.appendingPathComponent("selections.json"))
        history.navigate(to: first)
        history.navigate(to: current)
        try FileManager.default.removeItem(at: current)
        XCTAssertEqual(history.goBack(), first)
        XCTAssertFalse(history.getRecentSelections().contains(current))
    }

    // MARK: - Find Files History
    func testSearchHistoryPrunesOnlyMissingSearchDirectories() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let existing = root.appendingPathComponent("existing", isDirectory: true)
        let missing = root.appendingPathComponent("missing", isDirectory: true)
        for directory in [existing, missing] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        defer { try? FileManager.default.removeItem(at: root) }
        let prefix = "HistoryPruningTests.\(UUID().uuidString)."
        let manager = SearchHistoryManager(keyPrefix: prefix)
        defer {
            for key in [SearchHistoryManager.HistoryKey.fileNamePattern, .searchDirectory, .searchText] {
                MiMiDefaults.shared.removeObject(forKey: prefix + key.rawValue)
            }
        }
        let remote = "smb://user@example.test/share/"
        manager.add(existing.path, for: .searchDirectory)
        manager.add(missing.path, for: .searchDirectory)
        manager.add(remote, for: .searchDirectory)
        manager.add("*", for: .fileNamePattern)
        manager.add("needle", for: .searchText)
        try FileManager.default.removeItem(at: missing)
        XCTAssertEqual(manager.history(for: .searchDirectory), [remote, existing.path])
        XCTAssertEqual(manager.history(for: .fileNamePattern), ["*"])
        XCTAssertEqual(manager.history(for: .searchText), ["needle"])
        manager.add(missing.path, for: .searchDirectory)
        manager.remove(missing.path, for: .searchDirectory)
        XCTAssertFalse(manager.history(for: .searchDirectory).contains(missing.path))
    }

    // MARK: - Path Policy
    func testPathPolicyUsesFirmlinkSafeDirectoryCheckAndRemoteSchemes() throws {
        XCTAssertTrue(HistoryPathPolicy.isExistingLocalDirectory(URL(fileURLWithPath: "/tmp", isDirectory: true)))
        for scheme in ["sftp", "ftp", "smb", "afp", "webdavs", "s3"] {
            let url = try XCTUnwrap(URL(string: "\(scheme)://example.test/share/"))
            XCTAssertTrue(HistoryPathPolicy.shouldRetain(url), scheme)
            XCTAssertTrue(HistoryPathPolicy.canOpen(url), scheme)
            XCTAssertEqual(HistoryPathPolicy.pathString(for: url), url.absoluteString)
        }
    }
}
