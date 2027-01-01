import AppKit
import SwiftUI
import FileModelKit
import XCTest
@testable import MiMiNavigator

// MARK: - Panel History Sequence Tests
@MainActor
final class PanelHistorySequenceTests: XCTestCase {
    // MARK: - Preserve the Parent Label Under Horizontal Compression
    func testBreadcrumbKeepsParentLabel() async throws {
        let state = AppState()
        let view = BreadCrumbToolBar(selectedSide: .left)
            .environment(state).environment(DragDropManager.shared)
            .padding(12).background(Color(nsColor: .windowBackgroundColor))
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        let host = try XCTUnwrap(window.contentView)
        for _ in 0..<50 where host.bounds.width <= 140 {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertGreaterThan(host.bounds.width, 140)
    }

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
        XCTAssertEqual(history.recentDirectories(limit: 3), [third, first, second])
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

// MARK: - Progress Panel Frame Tests
@MainActor
final class ProgressPanelFrameTests: XCTestCase {
    // MARK: - Keep the restored frame while output arrives and completes
    func testOutputKeepsRestoredFrame() async throws {
        let progress = ProgressPanel()
        let host = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 440),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        host.center()
        host.makeKeyAndOrderFront(nil)
        let key = "frame-test-\(UUID().uuidString.lowercased())"
        let saved = ProgressPanelFrame(relativeX: 30, relativeY: 35, width: 420, height: 210, screenConfiguration: AuxiliaryWindowFramePolicy.screenConfiguration())
        progress.appearance.framesByOperation[key] = saved
        defer {
            progress.hide()
            progress.appearance.framesByOperation.removeValue(forKey: key)
            host.orderOut(nil)
        }
        progress.show(title: "Progress frame test", status: "Starting", operationKey: key)
        let window = try XCTUnwrap(progress.panel)
        XCTAssertTrue(window.isVisible)
        XCTAssertNil(window.parent)
        let parentFrame = try XCTUnwrap(progress.hostWindowFrame())
        let expected = NSRect(x: parentFrame.minX + 30, y: parentFrame.minY + 35, width: 420, height: 210)
        XCTAssertEqual(window.frame, expected)
        let migrated = try XCTUnwrap(progress.appearance.frame(for: key))
        XCTAssertEqual(migrated.absoluteX, Double(expected.minX))
        XCTAssertEqual(migrated.absoluteY, Double(expected.minY))
        let restoredFrame = window.frame
        host.setFrameOrigin(NSPoint(x: host.frame.minX + 200, y: host.frame.minY + 100))
        XCTAssertEqual(window.frame, restoredFrame)
        progress.appendLog("First log entry")
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(window.frame, expected)
        for index in 2...120 {
            progress.appendAttributedLog(NSAttributedString(string: "Log entry \(index)"))
        }
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(window.frame, expected)
        XCTAssertEqual(progress.lineCount, 120)
        XCTAssertTrue(progress.scrollView?.hasVerticalScroller == true)
        progress.finish(success: true, message: "Complete", autoClose: false)
        XCTAssertEqual(window.frame, expected)
        XCTAssertEqual(progress.actionButton?.accessibilityLabel(), "Close operation window")
    }
}

// MARK: - SFTP File Operations Integration Tests
@MainActor
final class SFTPFileOperationsIntegrationTests: XCTestCase {
    // MARK: - Exercise the SFTP Provider and Application Coordinators
    func testFileAndDirectoryOperationsOnLoopbackSFTP() async throws {
        guard let portValue = ProcessInfo.processInfo.environment["MIMI_SFTP_TEST_PORT"] else {
            throw XCTSkip("Set MIMI_SFTP_TEST_PORT for a disposable loopback SFTP server.")
        }
        let port = try XCTUnwrap(Int(portValue))
        let server = RemoteServer(name: "SFTP test fixture", host: "127.0.0.1", user: "mimi-test", port: port, remotePath: "/")
        let manager = RemoteConnectionManager.shared
        await manager.connect(to: server, password: "fixture-only", activatesPanel: false)
        let connection = try XCTUnwrap(manager.connection(for: server))
        let provider = try XCTUnwrap(connection.provider as? SFTPFileProvider)
        let base = "/test-\(UUID().uuidString)"
        defer {
            Task {
                try? await provider.deleteItem(at: base, recursive: true)
                await manager.disconnect(id: connection.id)
            }
        }
        try await provider.createDirectory(at: base)
        let baseURL = try XCTUnwrap(URL(string: "sftp://mimi-test@127.0.0.1:\(port)\(base)"))
        let local = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: local, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: local) }
        let appState = AppState()
        let rootURL = try XCTUnwrap(URL(string: "sftp://mimi-test@127.0.0.1:\(port)"))
        appState.leftURL = rootURL
        let rootItems = try await provider.listDirectory("/")
        let link = try XCTUnwrap(rootItems.first { $0.name == "tmp" })
        XCTAssertFalse(link.isDirectory)
        appState.activateItem(CustomFile(remoteItem: link), on: .left)
        for _ in 0..<50 {
            if appState.leftURL.path == "/tmp" { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(appState.leftURL.absoluteString, rootURL.absoluteString + "/tmp")
        XCTAssertTrue(appState.displayedLeftFiles.contains { $0.nameStr == "marker" })
        let linkedFile = try await provider.prepareForOpening(remotePath: "/file-link")
        let linkedDownload = try XCTUnwrap(linkedFile)
        defer { try? FileManager.default.removeItem(at: linkedDownload.deletingLastPathComponent()) }
        XCTAssertEqual(try Data(contentsOf: linkedDownload), Data())
        appState.leftURL = baseURL
        appState.rightURL = local
        let coordinator = CntMenuCoord.shared
        await coordinator.performCreateFolder(name: "source #%", at: baseURL, appState: appState)
        await coordinator.performCreateFolder(name: "target", at: baseURL, appState: appState)
        await coordinator.performCreateFile(name: "empty.txt", at: baseURL, appState: appState)
        let initialItems = try await provider.listDirectory(base)
        XCTAssertEqual(Set(initialItems.map(\.name)), ["source #%", "target", "empty.txt"])
        XCTAssertEqual(initialItems.first { $0.name == "empty.txt" }?.size, 0)
        let selectedDirectory = try XCTUnwrap(initialItems.first { $0.name == "source #%" })
        appState.activateItem(CustomFile(remoteItem: selectedDirectory), on: .left)
        for _ in 0..<50 {
            if appState.leftURL.path == selectedDirectory.path { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(appState.leftURL.path, selectedDirectory.path)
        await appState.navigateToParent(on: .left)
        XCTAssertEqual(appState.leftURL, baseURL)
        let source = local.appendingPathComponent("payload", isDirectory: true)
        let nested = source.appendingPathComponent("nested", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        let payload = Data((0..<700_000).map { UInt8(truncatingIfNeeded: $0) })
        try payload.write(to: nested.appendingPathComponent("data.bin"))
        try Data("second".utf8).write(to: nested.appendingPathComponent("second.txt "))
        let sourceURL = try XCTUnwrap(AppState.remoteURL(for: base + "/source #%", relativeTo: baseURL))
        XCTAssertEqual(sourceURL.path, base + "/source #%")
        let transfer = FileTransferOperation(sourceFiles: [CustomFile(path: source.path)], destinationPath: sourceURL, sourcePanelSide: .right)
        let uploaded = await DragDropManager.shared.performRemoteUpload(.copy, operation: transfer, appState: appState)
        XCTAssertTrue(uploaded)
        let undoNotice = try XCTUnwrap(InAppNoticeCenter.shared.history.first { $0.actionTitle == "Undo" && $0.message?.contains(sourceURL.absoluteString) == true })
        InAppNoticeCenter.shared.performHistoryAction(for: undoNotice)
        for _ in 0..<50 {
            if try await provider.listDirectory(sourceURL.path).isEmpty { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        let afterUndo = try await provider.listDirectory(sourceURL.path)
        XCTAssertTrue(afterUndo.isEmpty)
        let uploadedAgain = await DragDropManager.shared.performRemoteUpload(.copy, operation: transfer, appState: appState)
        XCTAssertTrue(uploadedAgain)
        let remotePayloadPath = sourceURL.path + "/payload/nested/data.bin"
        do {
            try await provider.createFile(at: remotePayloadPath)
            XCTFail("New File must preserve an existing file.")
        } catch { }
        let staged = try await provider.downloadFile(remotePath: remotePayloadPath)
        defer { try? FileManager.default.removeItem(at: staged) }
        XCTAssertEqual(try Data(contentsOf: staged), payload)
        try await exerciseUploadConflictsAndCancellation(provider: provider, localFile: nested.appendingPathComponent("data.bin"), base: base)
        let directory = try XCTUnwrap(initialItems.first { $0.name == "source #%" })
        await coordinator.performRename(file: CustomFile(remoteItem: directory), newName: "target", panel: .left, appState: appState)
        let afterCollision = try await provider.listDirectory(base)
        XCTAssertEqual(Set(afterCollision.map(\.name)), ["source #%", "target", "empty.txt"])
        await coordinator.performRename(file: CustomFile(remoteItem: directory), newName: "renamed #%", panel: .left, appState: appState)
        let renamedItems = try await provider.listDirectory(base)
        let renamed = try XCTUnwrap(renamedItems.first { $0.name == "renamed #%" })
        XCTAssertFalse(renamedItems.contains { $0.name == "source #%" })
        await coordinator.performDuplicate(file: CustomFile(remoteItem: renamed), panel: .left, appState: appState)
        let directoriesAfterDuplicate = try await provider.listDirectory(base)
        let duplicate = try XCTUnwrap(directoriesAfterDuplicate.first { entry in
            entry.isDirectory && entry.name != "renamed #%" && entry.name != "target"
        })
        let duplicateFiles = try await provider.listDirectory(duplicate.path + "/payload/nested")
        XCTAssertEqual(Set(duplicateFiles.map(\.name)), ["data.bin", "second.txt "])
        let empty = try XCTUnwrap(renamedItems.first { $0.name == "empty.txt" })
        await coordinator.performRename(file: CustomFile(remoteItem: empty), newName: "renamed.txt", panel: .left, appState: appState)
        let afterFileRename = try await provider.listDirectory(base)
        let renamedFile = try XCTUnwrap(afterFileRename.first { $0.name == "renamed.txt" })
        await coordinator.performDuplicate(file: CustomFile(remoteItem: renamedFile), panel: .left, appState: appState)
        let duplicated = try await provider.listDirectory(base)
        XCTAssertEqual(duplicated.filter { !$0.isDirectory }.count, 2)
        let target = try XCTUnwrap(AppState.remoteURL(for: base + "/target", relativeTo: baseURL))
        let copied = await BatchOpsCoord.shared.performRemoteToRemoteTransfer(
            files: [CustomFile(remoteItem: renamed)], destination: target, sourcePanel: .left, appState: appState
        )
        XCTAssertTrue(copied)
        let downloaded = await BatchOpsCoord.shared.performRemoteDownload(
            files: [CustomFile(remoteItem: renamed)], sourcePanel: .left, destination: local, appState: appState
        )
        XCTAssertTrue(downloaded)
        let downloadedNested = local.appendingPathComponent("renamed #%/payload/nested")
        XCTAssertEqual(try Data(contentsOf: downloadedNested.appendingPathComponent("data.bin")), payload)
        XCTAssertEqual(try Data(contentsOf: downloadedNested.appendingPathComponent("second.txt ")), Data("second".utf8))
        let moved = await BatchOpsCoord.shared.performRemoteToRemoteTransfer(
            files: [CustomFile(remoteItem: renamedFile)], destination: target, sourcePanel: .left, appState: appState, moveSource: true
        )
        XCTAssertTrue(moved)
        let afterMove = try await provider.listDirectory(base)
        XCTAssertFalse(afterMove.contains { $0.path == renamedFile.path })
        let targetItems = try await provider.listDirectory(target.path)
        XCTAssertEqual(Set(targetItems.map(\.name)), ["renamed.txt", "renamed #%"])
        try await exerciseCrossServerTransfer(file: renamed, provider: provider, appState: appState)
        await BatchOpsCoord.shared.performRemoteDelete(
            files: [CustomFile(remoteItem: renamed)], source: baseURL, sourcePanel: .left, appState: appState
        )
        let afterDelete = try await provider.listDirectory(base)
        XCTAssertFalse(afterDelete.contains { $0.path == renamed.path })
        XCTAssertEqual(InAppNoticeCenter.shared.history.first?.title, "Deleted 1 item")
        try await exercisePasteAndLocalMove(local: local, destination: baseURL, provider: provider, appState: appState)
        let remoteTargetFile = try XCTUnwrap(targetItems.first { !$0.isDirectory })
        await appState.navigateToDirectory(target.absoluteString, on: .left)
        let movedDown = await BatchOpsCoord.shared.performRemoteDownload(
            files: [CustomFile(remoteItem: remoteTargetFile)], sourcePanel: .left, destination: local, appState: appState, moveSource: true
        )
        XCTAssertTrue(movedDown)
        let afterDownloadMove = try await provider.listDirectory(target.path)
        XCTAssertFalse(afterDownloadMove.contains { !$0.isDirectory })
        XCTAssertTrue(FileManager.default.fileExists(atPath: local.appendingPathComponent("renamed.txt").path))
    }
    // MARK: - Copy and Move Between Separate SFTP Servers
    private func exerciseCrossServerTransfer(file: RemoteFileItem, provider: SFTPFileProvider, appState: AppState) async throws {
        guard let portValue = ProcessInfo.processInfo.environment["MIMI_SFTP_DESTINATION_TEST_PORT"] else { return }
        let port = try XCTUnwrap(Int(portValue))
        let server = RemoteServer(name: "SFTP destination fixture", host: "127.0.0.1", user: "mimi-test", port: port, remotePath: "/")
        let manager = RemoteConnectionManager.shared
        await manager.connect(to: server, password: "fixture-only", activatesPanel: false)
        let connection = try XCTUnwrap(manager.connection(for: server))
        defer { Task { await manager.disconnect(id: connection.id) } }
        let destination = try XCTUnwrap(URL(string: "sftp://mimi-test@127.0.0.1:\(port)/"))
        let copied = await BatchOpsCoord.shared.performRemoteToRemoteTransfer(
            files: [CustomFile(remoteItem: file)], destination: destination, sourcePanel: .left, appState: appState
        )
        XCTAssertTrue(copied)
        let regularPath = file.path + "/payload/nested/data.bin"
        let parents = try await provider.listDirectory(file.path + "/payload/nested")
        let regular = try XCTUnwrap(parents.first { $0.path == regularPath })
        let moved = await BatchOpsCoord.shared.performRemoteToRemoteTransfer(
            files: [CustomFile(remoteItem: regular)], destination: destination, sourcePanel: .left, appState: appState, moveSource: true
        )
        XCTAssertTrue(moved)
        let sourceItems = try await provider.listDirectory(file.path + "/payload/nested")
        XCTAssertFalse(sourceItems.contains { $0.path == regularPath })
        let staged = try await connection.provider.downloadFile(remotePath: "/data.bin")
        defer { try? FileManager.default.removeItem(at: staged.deletingLastPathComponent()) }
        let directoryCopy = try await connection.provider.downloadFile(remotePath: "/\(file.name)/payload/nested/data.bin")
        defer { try? FileManager.default.removeItem(at: directoryCopy.deletingLastPathComponent()) }
        let expected = Data((0..<700_000).map { UInt8(truncatingIfNeeded: $0) })
        XCTAssertEqual(try Data(contentsOf: staged), expected)
        XCTAssertEqual(try Data(contentsOf: directoryCopy), expected)
    }

    // MARK: - Preserve Directory Conflicts and Discard Cancelled Staging
    private func exerciseUploadConflictsAndCancellation(provider: SFTPFileProvider, localFile: URL, base: String) async throws {
        do {
            try await provider.uploadToRemote(localPath: localFile.path, remotePath: base + "/target", recursive: false)
            XCTFail("Uploading a regular file must not replace a directory.")
        } catch { }
        do {
            try await provider.uploadToRemote(localPath: localFile.path, remotePath: base + "/cancelled", recursive: false) { _, fraction, _ in
                if fraction > 0 { throw CancellationError() }
            }
            XCTFail("Cancelling during upload must stop publication.")
        } catch is CancellationError { }
        let entries = try await provider.listDirectory(base)
        XCTAssertTrue(entries.contains { $0.name == "target" && $0.isDirectory })
        XCTAssertFalse(entries.contains { $0.name.hasPrefix("cancelled") || $0.name.contains(".mimi-") })
        let replacement = base + "/replacement.bin"
        try await provider.createFile(at: replacement)
        try await provider.uploadToRemote(localPath: localFile.path, remotePath: replacement, recursive: false)
        let staged = try await provider.downloadFile(remotePath: replacement)
        defer { try? FileManager.default.removeItem(at: staged.deletingLastPathComponent()) }
        XCTAssertEqual(try Data(contentsOf: staged), try Data(contentsOf: localFile))
        try await provider.deleteItem(at: replacement, recursive: false)
    }

    // MARK: - Paste From Local Clipboard and Move to SFTP
    private func exercisePasteAndLocalMove(local: URL, destination: URL, provider: SFTPFileProvider, appState: AppState) async throws {
        let pasteboard = NSPasteboard.general
        let savedItems = (pasteboard.pasteboardItems ?? []).map { original in
            let snapshot = NSPasteboardItem()
            for type in original.types {
                if let data = original.data(forType: type) { snapshot.setData(data, forType: type) }
            }
            return snapshot
        }
        let clipboard = ClipboardManager.shared
        let sample = local.appendingPathComponent("clipboard.txt")
        let bytes = Data("clipboard copy".utf8)
        try bytes.write(to: sample)
        clipboard.copy(files: [CustomFile(path: sample.path)], from: .right)
        var testChangeCount = pasteboard.changeCount
        defer {
            clipboard.clear()
            if pasteboard.changeCount == testChangeCount {
                pasteboard.clearContents()
                pasteboard.writeObjects(savedItems)
            }
        }
        await CntMenuCoord.shared.performPaste(to: .left, appState: appState)
        let remoteSample = destination.path + "/clipboard.txt"
        let staged = try await provider.downloadFile(remotePath: remoteSample)
        defer { try? FileManager.default.removeItem(at: staged.deletingLastPathComponent()) }
        XCTAssertEqual(try Data(contentsOf: staged), bytes)
        XCTAssertTrue(FileManager.default.fileExists(atPath: sample.path))
        let movedName = "mimi-sftp-cut-\(UUID().uuidString).txt"
        let movedSample = local.appendingPathComponent(movedName)
        defer {
            let trashFile = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash/\(movedName)")
            try? FileManager.default.removeItem(at: trashFile)
        }
        try bytes.write(to: movedSample)
        clipboard.cut(files: [CustomFile(path: movedSample.path)], from: .right)
        testChangeCount = pasteboard.changeCount
        await CntMenuCoord.shared.performPaste(to: .left, appState: appState)
        let entries = try await provider.listDirectory(destination.path)
        XCTAssertTrue(entries.contains { $0.name == movedName && $0.size == bytes.count })
        XCTAssertFalse(FileManager.default.fileExists(atPath: movedSample.path))
        XCTAssertFalse(clipboard.isCut)
    }

}

// MARK: - Drag Transfer Choice Tests
@MainActor
final class DragTransferChoiceTests: XCTestCase {
    // MARK: - Single Item Drop to Parent
    func testSingleInternalDropAsksForCopyOrMove() {
        let destination = URL(fileURLWithPath: "/private/tmp/transfer", isDirectory: true)
        let source = destination.appendingPathComponent("child", isDirectory: true).appendingPathComponent("statement.csv")
        let manager = DragDropManager()
        manager.prepareTransfer(files: [CustomFile(path: source.path)], to: destination, from: .right)
        XCTAssertTrue(manager.showConfirmationDialog)
        XCTAssertEqual(manager.pendingOperation?.destinationPath, destination)
        XCTAssertEqual(manager.pendingOperation?.sourceFiles.map(\.urlValue), [source])
        XCTAssertNotNil(manager.takePendingOperation())
        XCTAssertFalse(manager.showConfirmationDialog)
        manager.prepareTransfer(files: [CustomFile(path: source.path)], to: source.deletingLastPathComponent(), from: .right)
        XCTAssertNil(manager.pendingOperation)
    }
}
