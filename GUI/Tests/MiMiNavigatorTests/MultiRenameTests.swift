// MultiRenameTests.swift
// MiMiNavigatorTests

import ExternalToolsKit
import ImageIO
import FileModelKit
import Foundation
import SQLite3
import SwiftUI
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

// MARK: - AttributeTargetTests
final class AttributeTargetTests: XCTestCase {
    // MARK: - Temporary selection
    private func selection() throws -> [URL] {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let urls = ["one", "two"].map { folder.appendingPathComponent($0) }
        addTeardownBlock {
            for url in urls { chflags(url.path, 0) }
            try FileManager.default.removeItem(at: folder)
        }
        for url in urls { try Data().write(to: url) }
        return urls
    }

    // MARK: - Mixed permissions and all three dates
    func testBatchPreservesUnselectedBits() throws {
        let urls = try selection()
        XCTAssertEqual(chmod(urls[0].path, 0o600), 0)
        XCTAssertEqual(chmod(urls[1].path, 0o644), 0)
        let times = [100, 200, 300].map { Date(timeIntervalSince1970: $0) }
        let edit = AttributeEdit(dates: Dictionary(uniqueKeysWithValues: zip(AttributeTarget.dates, times)),
                                 permissions: [0o100: true], flags: [UInt32(UF_HIDDEN): true])
        for item in try AttributeTarget.load(urls) { try item.apply(edit) }
        let updated = try AttributeTarget.load(urls)
        XCTAssertEqual(updated.map(\.mode), [0o700, 0o744])
        for item in updated {
            XCTAssertEqual(item.times, times)
            XCTAssertNotEqual(item.flags & UInt32(UF_HIDDEN), 0)
        }
    }

    // MARK: - Lock state changes after inspection
    func testUnlockPreservesHiddenFlag() throws {
        let urls = try selection()
        let original = try AttributeTarget.load(urls)[0]
        try original.apply(AttributeEdit(flags: [AttributeTarget.lock: true, UInt32(UF_HIDDEN): true]))
        let locked = try AttributeTarget.load(urls)[0]
        XCTAssertTrue(locked.editable.isEmpty)
        XCTAssertTrue(locked.canUnlock)
        XCTAssertThrowsError(try original.apply(AttributeEdit(permissions: [0o100: true])))
        try locked.apply(AttributeEdit(flags: [AttributeTarget.lock: false]))
        let result = try AttributeTarget.load(urls)[0]
        XCTAssertFalse(result.locked)
        XCTAssertNotEqual(result.flags & UInt32(UF_HIDDEN), 0)
    }

    // MARK: - Replacement and symlink protection
    func testReplacementAndSymlinkAreRejected() throws {
        let urls = try selection()
        let original = try AttributeTarget.load(urls)[0]
        try FileManager.default.moveItem(at: urls[0], to: urls[0].appendingPathExtension("saved"))
        try Data().write(to: urls[0])
        XCTAssertThrowsError(try original.apply(AttributeEdit(permissions: [0o100: true])))
        try FileManager.default.removeItem(at: urls[0])
        try FileManager.default.createSymbolicLink(at: urls[0], withDestinationURL: urls[1])
        XCTAssertThrowsError(try AttributeTarget.load(urls))
    }
}

// MARK: - Toolbar settings
@MainActor
final class ToolbarSettingsTests: XCTestCase {
    func testHiddenCommandsStayHiddenAcrossLaunches() {
        let order = ToolbarItemID.defaultOrder.map(\.rawValue)
        XCTAssertEqual(ToolbarStore.restoredVisibility(order: order, visible: ["refresh"]), [.refresh])
        XCTAssertEqual(ToolbarStore.restoredVisibility(order: order, visible: ["memory"]), [.refresh, .memory])
        XCTAssertTrue(ToolbarStore.restoredVisibility(order: ["refresh"], visible: ["refresh"]).contains(.settings))
        XCTAssertFalse(ToolbarStore.restoredVisibility(order: ["refresh"], visible: ["refresh"]).contains(.multiRename))
    }

    func testToolbarIsSearchableByCommandAndFitsNarrowSettings() {
        XCTAssertTrue(SettingsSection.toolbar.searchableText.localizedCaseInsensitiveContains("Hidden Files"))
        let pane = SettingsToolbarPane().groupBoxStyle(SettingsFluentGroupBoxStyle())
        let host = NSHostingController(rootView: pane)
        XCTAssertLessThanOrEqual(host.sizeThatFits(in: CGSize(width: 352, height: 1400)).width, 352)
    }
}

// MARK: - Managed Qwen installation
final class QwenInstallationTests: XCTestCase {
    // MARK: - The Homebrew lock failure must be actionable without exposing raw output
    @MainActor
    func testInstallerPermissionError() async throws {
        let diagnostic = "Error: Permission denied @ rb_sysopen - /opt/homebrew/var/homebrew/locks/private-id.lock"
        do {
            _ = try await LocalProcess.run(URL(filePath: "/bin/zsh"), ["-fc", "print -u2 -- \"$1\"; exit 1", "fixture", diagnostic], "", installer: true)
            XCTFail("Expected installer failure")
        } catch let error as QwenSetupError {
            XCTAssertTrue(error.localizedDescription.contains("lock files"))
            XCTAssertTrue(error.localizedDescription.contains("brew install llama.cpp"))
            XCTAssertFalse(error.localizedDescription.contains("private-id"))
        }
    }
}

// MARK: - StabilityTests
final class StabilityTests: XCTestCase {
    // MARK: - Preserve plist output and codesign diagnostics
    func testInstallerDrainsBothStreams() throws {
        let args = ["-c", "printf '%1048576s' x >&2; printf '%1048576s' y"]
        let output = try UpdateInstaller.run("/bin/zsh", args, timeout: 5)
        XCTAssertEqual(output.count, 1048576)
        XCTAssertEqual(output.last, 121)
        let both = try UpdateInstaller.run("/bin/zsh", args, includeErrorOutput: true, timeout: 5)
        XCTAssertEqual(both.count, 2097152)
        XCTAssertEqual(both.last, 120)
    }

    // MARK: - Nonzero exit and bounded wait
    func testInstallerFailureAndTimeout() {
        XCTAssertThrowsError(try UpdateInstaller.run("/bin/zsh", ["-c", "printf failure >&2; exit 7"])) {
            XCTAssertEqual(($0 as NSError).code, 7)
            XCTAssertEqual($0.localizedDescription, "failure")
        }
        XCTAssertThrowsError(try UpdateInstaller.run("/bin/sleep", ["10"], timeout: 0.1)) {
            XCTAssertEqual(($0 as? POSIXError)?.code, .ETIMEDOUT)
        }
    }
}

extension StabilityTests {
    // MARK: - Preserve unrelated files while rotating delay reports
    func testStallSampleRetention() throws {
        let manager = FileManager.default
        let folder = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: folder) }
        let other = folder.appendingPathComponent("stall-notes.txt")
        try Data().write(to: other)
        let reports = try (1...5).map { index in
            let url = folder.appendingPathComponent("stall-\(UUID().uuidString).txt")
            try Data().write(to: url)
            try manager.setAttributes([.modificationDate: Date(timeIntervalSince1970: Double(index))], ofItemAtPath: url.path)
            return url
        }
        try StallSample.prune(folder)
        let remaining = try manager.contentsOfDirectory(atPath: folder.path)
        XCTAssertEqual(Set(remaining), Set(([other] + reports.suffix(3)).map(\.lastPathComponent)))
    }
}

extension StabilityTests {
    // MARK: - Bound sampling on both sides of the old stride boundary
    @MainActor
    func testAutoFitSampleIndices() {
        for count in [0, 1, 200, 500, 501, 799, 800, 2000, 50000, 1000000] {
            let indices = ColumnAutoFitMeasurer.sampleIndices(count: count)
            XCTAssertEqual(indices.count, min(500, count))
            XCTAssertEqual(indices, Set(indices).sorted())
            XCTAssertEqual(Array(indices.prefix(200)), Array(0..<min(200, count)))
            XCTAssertEqual(indices.last, count > 0 ? count - 1 : nil)
        }
    }

    // MARK: - Keep measurements separate across fonts and cache trims
    @MainActor
    func testAutoFitWidthCache() {
        let texts = ["2026", "2026", "📂", "漢字", "Jahr", String(repeating: "W", count: 300)]
        for size in [12.0, 24.0, 12.0] {
            let font = NSFont.systemFont(ofSize: size)
            let expected = texts.map { ($0 as NSString).size(withAttributes: [.font: font]).width }
            XCTAssertEqual(ColumnAutoFitMeasurer.measuredTextWidths(texts, font: font), expected)
        }
        ColumnAutoFitMeasurer.clearCache()
    }
}

extension StabilityTests {
    // MARK: - Metadata changes and panel isolation
    @MainActor
    func testDirectoryMetadataOnlyResortsAffectedColumns() {
        let state = AppState()
        state.sortKey = .name
        let initial = state.leftFilesVersion
        let metadata = state.leftPanel.metadataVersion
        state.directoryMetadataChanged(on: .left, size: false, children: false)
        XCTAssertEqual(state.leftPanel.metadataVersion, metadata)
        state.directoryMetadataChanged(on: .left, size: true, children: false)
        XCTAssertEqual(state.leftPanel.metadataVersion, metadata + 1)
        XCTAssertEqual(state.leftFilesVersion, initial)
        state.sortKey = .size
        state.directoryMetadataChanged(on: .left, size: true, children: false)
        XCTAssertEqual(state.leftFilesVersion, initial + 1)
        state.sortKey = .childCount
        let right = state.rightFilesVersion
        state.directoryMetadataChanged(on: .right, size: false, children: true)
        XCTAssertEqual(state.rightFilesVersion, right + 1)
        XCTAssertEqual(state.leftFilesVersion, initial + 1)
    }

    // MARK: - Empty folders and symlinks with a namesake child
    @MainActor
    func testDirectorySizeTarget() async throws {
        let fm = FileManager.default
        let parent = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let target = parent.appendingPathComponent("target")
        let alias = parent.appendingPathComponent("shortcut")
        try fm.createDirectory(at: target, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: parent) }
        let empty = await DirectorySizeTarget.isEmpty(target)
        XCTAssertTrue(empty)
        try fm.createDirectory(at: target.appendingPathComponent("shortcut"), withIntermediateDirectories: false)
        try fm.createSymbolicLink(at: alias, withDestinationURL: target)
        let resolved = await DirectorySizeTarget.resolve(alias, name: "shortcut")
        XCTAssertEqual(resolved.path, target.resolvingSymlinksInPath().path)
        let containsFolder = await DirectorySizeTarget.isEmpty(target)
        XCTAssertFalse(containsFolder)
    }
}

// MARK: - Idle cache policy
extension StabilityTests {
    // MARK: - All input devices count as activity
    func testSessionIdleTimeIncludesRecentInput() throws {
        let anyInput = try XCTUnwrap(MemoryDiagnostics.anyInputEvent)
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
        XCTAssertTrue(idle.isFinite)
        XCTAssertGreaterThanOrEqual(idle, 0)
        XCTAssertEqual(anyInput.rawValue, UInt32.max)
    }
}

// MARK: - Tracking diagnostics
extension StabilityTests {
    // MARK: - Nested tracking with structural changes
    @MainActor
    func testMenuDiagnosticsCloseNestedActivities() {
        let observer = MenuTrackingDiagnostics()
        observer.start()
        defer { observer.stop() }
        let center = NotificationCenter.default
        let outer = NSMenu()
        let inner = NSMenu()
        center.post(name: NSMenu.didBeginTrackingNotification, object: outer)
        center.post(name: NSMenu.didBeginTrackingNotification, object: inner)
        inner.addItem(withTitle: "Probe", action: nil, keyEquivalent: "")
        inner.removeItem(at: 0)
        center.post(name: NSMenu.didEndTrackingNotification, object: inner)
        XCTAssertTrue(DiagnosticActivity.shared.snapshot().components(separatedBy: " recent=")[0].contains("menu:"))
        center.post(name: NSMenu.didEndTrackingNotification, object: outer)
        XCTAssertFalse(DiagnosticActivity.shared.snapshot().components(separatedBy: " recent=")[0].contains("menu:"))
    }
}

// MARK: - Cleanup test isolation
extension StabilityTests {
    // MARK: - Keep hosted tests away from the user cache
    func testCleanupStorageIsolation() async throws {
        XCTAssertTrue(ProcessInfo.isNavigatorTestHost)
        let sharedPath = await JunkScanDatabase.shared.storagePath()
        XCTAssertEqual(sharedPath, "")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("fixture.sqlite")
        let fixture = JunkScanDatabase(databaseURL: url)
        let path = await fixture.storagePath()
        XCTAssertEqual(path.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath() }, url.resolvingSymlinksInPath())
    }
}

// MARK: - SQLite storage probe
private extension JunkScanDatabase {
    func storagePath() -> String? {
        guard let database, let path = sqlite3_db_filename(database, "main") else { return nil }
        return String(cString: path)
    }
}

// MARK: - Supergif integration
@MainActor
final class SupergifTests: XCTestCase {
    // MARK: - Video presets and real clip encoding
    func testTrimmedVideo() async throws {
        XCTAssertEqual(MediaConversionPreset.defaultPreset(for: .mp4, target: .gif), .gifAutomatic)
        XCTAssertEqual(MediaConversionPreset.presets(for: .mov).compactMap(\.supergifRate), ["1", "0.5", "1", "2.5"])
        guard ExternalToolCatalog.supergif.isInstalled else { throw XCTSkip("Supergif unavailable") }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("test input.mp4"), target = directory.appendingPathComponent("test output.gif")
        let args = ["-v", "error", "-f", "lavfi", "-i", "testsrc2=size=320x180:rate=20", "-t", "2", "-c:v", "mpeg4", source.path]
        try await MediaConversionService.shared.runProcess(executablePath: ConversionTool.ffmpegPath, arguments: args, panel: .shared)
        try await MediaConversionService.shared.runVideoGIF(source: source, target: target, format: .mp4, preset: .gifSupergifBalanced,
            options: MediaConversionOptions(clipStartSeconds: 0.5, clipDurationSeconds: 1), panel: .shared)
        XCTAssertEqual(CGImageSourceGetCount(try XCTUnwrap(CGImageSourceCreateWithURL(target as CFURL, nil))), 20)
    }
}
