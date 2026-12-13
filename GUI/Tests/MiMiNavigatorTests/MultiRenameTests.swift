// MultiRenameTests.swift
// MiMiNavigatorTests

import FileModelKit
import Foundation
import XCTest

@testable import MiMiNavigator

// MARK: - Multi Rename Tests
final class MultiRenameTests: XCTestCase {
    func testPatternExpandsNameExtensionAndCounter() {
        let source = MultiRenameSource(url: URL(fileURLWithPath: "/tmp/Report.txt"), isDirectory: false)
        let rule = MultiRenameRule(nameMask: "[C]-[N]", extensionMask: "[E]", counterStart: 7, counterDigits: 3)
        XCTAssertEqual(MultiRenamePattern.proposedName(for: source, index: 0, rule: rule), "007-Report.txt")
    }

    func testPreviewRejectsDuplicateTargets() {
        let sources = [
            MultiRenameSource(url: URL(fileURLWithPath: "/tmp/one.txt"), isDirectory: false),
            MultiRenameSource(url: URL(fileURLWithPath: "/tmp/two.txt"), isDirectory: false),
        ]
        let rule = MultiRenameRule(nameMask: "same", extensionMask: "[E]")
        XCTAssertTrue(MultiRenameEngine.preview(sources: sources, rule: rule).allSatisfy { $0.issue == "Duplicate target name" })
    }

    func testEngineSupportsNameSwap() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = directory.appendingPathComponent("first.txt")
        let second = directory.appendingPathComponent("second.txt")
        try Data("first".utf8).write(to: first)
        try Data("second".utf8).write(to: second)
        let items = [
            MultiRenamePreviewItem(source: MultiRenameSource(url: first, isDirectory: false), proposedName: "second.txt", issue: nil),
            MultiRenamePreviewItem(source: MultiRenameSource(url: second, isDirectory: false), proposedName: "first.txt", issue: nil),
        ]
        let result = try await MultiRenameEngine().rename(items)
        XCTAssertEqual(result.renamedCount, 2)
        XCTAssertEqual(try String(contentsOf: first, encoding: .utf8), "second")
        XCTAssertEqual(try String(contentsOf: second, encoding: .utf8), "first")
    }

    // MARK: - Name boundaries and Unicode
    func testEditedNamePolicy() {
        let examples = [
            ("  My  Report \u{00a0}.  tar . gz\u{200B}", "My  Report.tar.gz"),
            ("\u{FEFF}. config . local \t", ".config.local"),
            ("\u{202E}Фото .\u{2060} jpg\u{FFFD}", "Фото.jpg"),
            ("A\u{200D} .\n . B", "A..B"),
            ("👩‍💻 ❤️ . png", "👩‍💻 ❤️.png"),
            ("\u{200B} \t\u{00AD}", ""),
            (" . . ", ".."),
            ("Cafe\u{301} . txt", "Café.txt")
        ]
        for (raw, expected) in examples {
            let value = EditedNamePolicy.normalized(raw)
            XCTAssertEqual(Array(value.utf8), Array(expected.utf8))
            XCTAssertEqual(EditedNamePolicy.normalized(value), value)
        }
    }

    // MARK: - Preview conflicts after cleanup
    func testNormalizationPrecedesDuplicateDetection() {
        let sources = ["Test .txt", "Test.txt"].map {
            MultiRenameSource(url: URL(fileURLWithPath: "/tmp/\($0)"), isDirectory: false)
        }
        let items = MultiRenameEngine.preview(sources: sources, rule: MultiRenameRule())
        let preview = MultiRenamePreview(items: items)
        XCTAssertFalse(preview.canRename)
        XCTAssertTrue(preview.statusText.contains("check highlighted names"))
        XCTAssertTrue(items.allSatisfy { $0.proposedName == "Test.txt" && $0.issue == "Duplicate target name" })
    }

    // MARK: - Inline commit and batch preview on disk
    @MainActor
    func testEditedNamesOnDisk() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = directory.appendingPathComponent("original.txt")
        let target = directory.appendingPathComponent("My Report.txt")
        try Data("payload".utf8).write(to: original)
        let state = AppState()
        state.leftURL = directory
        state.rightURL = directory
        let file = CustomFile(name: original.lastPathComponent, path: original.path)
        state.displayedLeftFiles = [file]
        state.inlineRename.begin(fileID: AnyHashable(file.id), fileName: file.nameStr, panelTag: 0)
        state.inlineRename.editedName = "  My Report \u{200B}. txt "
        InlineRenameCommitter.commit(file: file, panel: .right, appState: state)
        XCTAssertTrue(state.inlineRename.isActive)
        InlineRenameCommitter.commit(file: file, panel: .left, appState: state)
        for _ in 0..<100 where !FileManager.default.fileExists(atPath: target.path) {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(try Data(contentsOf: target), Data("payload".utf8))
        let source = MultiRenameSource(url: target, isDirectory: false)
        let rule = MultiRenameRule(nameMask: " [N] . final ", extensionMask: " [E] ")
        let items = MultiRenameEngine.preview(sources: [source], rule: rule)
        XCTAssertEqual(items.first?.proposedName, "My Report.final.txt")
        let result = try await MultiRenameEngine().rename(items)
        XCTAssertEqual(result.renamedCount, 1)
        XCTAssertEqual(try Data(contentsOf: directory.appendingPathComponent("My Report.final.txt")), Data("payload".utf8))
    }
}
