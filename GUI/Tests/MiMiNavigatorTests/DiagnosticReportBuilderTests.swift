import AppKit
import SwiftUI
import XCTest
@testable import MiMiNavigator
// MARK: - Diagnostic Report Builder Tests
final class DiagnosticReportBuilderTests: XCTestCase {
    // MARK: - Personal Identifiers
    func testSanitizeRemovesHomeUserHostAndEmail() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let user = NSUserName()
        let source = "path=\(home)/Documents user=\(user) remote=sftp://\(user)@192.168.1.42/home email=person@example.com"
        let result = DiagnosticReportBuilder.sanitize(source)
        XCTAssertFalse(result.contains(home))
        XCTAssertFalse(result.contains("192.168.1.42"))
        XCTAssertFalse(result.contains("person@example.com"))
        XCTAssertTrue(result.contains("[HOME]"))
        XCTAssertTrue(result.contains("[REMOTE]"))
    }
    // MARK: - Secrets
    func testSanitizeRemovesCommonSecrets() {
        let source = "token=abc123 password: hunter2 api_key=private authorization=Bearer-secret"
        let result = DiagnosticReportBuilder.sanitize(source)
        XCTAssertFalse(result.contains("abc123"))
        XCTAssertFalse(result.contains("hunter2"))
        XCTAssertFalse(result.contains("private"))
        XCTAssertFalse(result.contains("Bearer-secret"))
        XCTAssertEqual(result.components(separatedBy: "[REDACTED]").count - 1, 4)
    }
    // MARK: - Comment Length
    func testReportKeepsErrorWithinCommentLimitWithoutLogs() {
        let report = DiagnosticReportBuilder.make(title: "Connection Failed", message: "SFTP timed out after 30 seconds " + String(repeating: "x", count: 1_000))
        XCTAssertLessThanOrEqual(report.count, DiagnosticReportBuilder.maximumCommentCharacters)
        XCTAssertTrue(report.contains("Connection Failed"))
        XCTAssertTrue(report.contains("SFTP timed out after 30 seconds"))
        XCTAssertFalse(report.contains("Relevant log excerpt"))
    }
    // MARK: - Version Sanitization
    func testSanitizePreservesVersionButRedactsIPAddress() {
        let result = DiagnosticReportBuilder.sanitize("version 0.9.9.6.3 host 192.168.1.42")
        XCTAssertTrue(result.contains("0.9.9.6.3"))
        XCTAssertTrue(result.contains("[IP]"))
    }
}
// MARK: - Application Lifecycle Tests
@MainActor
final class ApplicationLifecycleTests: XCTestCase {
    // MARK: - Old Dismissal Must Not Hide New Progress
    func testImmediateProgressReuse() async throws {
        let progress = ProgressPanel()
        progress.show(title: "First", status: "Starting")
        defer { progress.hide() }
        progress.hide()
        progress.show(title: "Second", status: "Running")
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertTrue(progress.isVisible)
        XCTAssertEqual(progress.titleLabel?.stringValue, "Second")
    }
    // MARK: - Release Hidden Media Content
    func testMediaDismissalReleasesPreview() async throws {
        let media = MediaInfoPanel.shared
        for _ in 0..<3 {
            media.show(title: "Preview", text: "Info")
            media.previewImage = NSImage(size: NSSize(width: 64, height: 64))
            weak let image = media.previewImage
            media.hide()
            for _ in 0..<50 where media.panel != nil { try await Task.sleep(for: .milliseconds(10)) }
            XCTAssertNil(media.panel)
            XCTAssertNil(media.previewImage)
            XCTAssertNil(image)
            XCTAssertTrue(media.rawText.isEmpty)
        }
    }
    // MARK: - Worker Ownership
    func testShutdownStopsOnlyOwnedTools() async throws {
        let worker = Process()
        let input = Pipe()
        worker.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
        worker.standardInput = input
        worker.standardOutput = FileHandle.nullDevice
        worker.arguments = ["-c"]
        try worker.run()
        defer { if worker.isRunning { worker.terminate() } }
        let other = Process()
        other.executableURL = URL(fileURLWithPath: "/bin/sleep")
        other.arguments = ["5"]
        try other.run()
        defer { if other.isRunning { other.terminate() } }
        XCTAssertNil(HelperProcessCleanup.Worker(other.processIdentifier))
        XCTAssertNil(HelperProcessCleanup.Worker(getpid()))
        let child = try XCTUnwrap(HelperProcessCleanup.active().first { $0.pid == worker.processIdentifier })
        await HelperProcessCleanup.stop([child])
        XCTAssertNil(HelperProcessCleanup.Worker(worker.processIdentifier))
        XCTAssertTrue(other.isRunning)
    }
    // MARK: - Prompt Deferral
    func testDeclineAndManualReopen() async throws {
        let coordinator = UpdateCoordinator.shared
        XCTAssertEqual(UpdateCoordinator.automaticCheckInterval, .seconds(7200))
        coordinator.stopChecks()
        let checker = UpdateChecker.shared
        for _ in 0..<50 where checker.isChecking { try await Task.sleep(for: .milliseconds(20)) }
        let previous = checker.latestRelease
        defer {
            checker.updateAvailable = false
            checker.latestRelease = previous
            coordinator.close()
        }
        checker.latestRelease = GitHubRelease(tagName: "v1.0", name: "Test", body: "Test", htmlURL: "", publishedAt: "", assets: [])
        checker.updateAvailable = true
        coordinator.showPanel(startCheck: false)
        try await Task.sleep(for: .milliseconds(300))
        let window = try XCTUnwrap(NSApp.windows.first { $0.title == "Software Update" && $0.isVisible })
        XCTAssertFalse(coordinator.deferredUntilRelaunch)
        window.performClose(nil)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertFalse(window.isVisible)
        XCTAssertTrue(coordinator.deferredUntilRelaunch)
        coordinator.checkForUpdates()
        XCTAssertTrue(NSApp.windows.contains { $0.title == "Software Update" && $0.isVisible })
    }
}
// MARK: - Resource Diagnostics Tests
final class ResourceDiagnosticsTests: XCTestCase {
    // MARK: - Per Core CPU Accounting
    func testCPUUsesElapsedTimeAndAllowsMultipleCores() throws {
        let first = ProcessCPUSample(elapsed: 14, consumed: 3)
        let next = ProcessCPUSample(elapsed: 16, consumed: 6)
        XCTAssertNil(first.percent(since: nil))
        XCTAssertNil(first.percent(since: first))
        XCTAssertNil(first.percent(since: next))
        XCTAssertEqual(try XCTUnwrap(next.percent(since: first)), 150, accuracy: 0.001)
    }
    // MARK: - Read a Live Snapshot
    @MainActor
    func testLiveProcessCountersIncludeUnmanagedChild() async throws {
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep")
        child.arguments = ["5"]
        try child.run()
        defer { if child.isRunning { child.terminate() } }
        let scanner = try XCTUnwrap(AppState().scanner)
        let sample = await ResourceDiagnostics.read(scanner: scanner)
        XCTAssertTrue(sample.children.contains("sleep (\(child.processIdentifier))"))
        XCTAssertGreaterThan(sample.memory.footprintBytes, 0)
        XCTAssertGreaterThan(sample.threads, 0)
        XCTAssertNotNil(sample.cpu)
        XCTAssertEqual(sample.scans, 0)
        XCTAssertNil(HelperProcessCleanup.Worker(child.processIdentifier))
    }
}
// MARK: - Window materials
@MainActor
final class WindowMaterialTests: XCTestCase {
    // MARK: - Accessibility fallback
    func testReduceTransparencyKeepsPreferencesIntact() {
        for style in WindowMaterialStyle.allCases {
            XCTAssertEqual(style.resolved(reduceTransparency: false), style)
            XCTAssertEqual(style.resolved(reduceTransparency: true), style.usesWash ? .solid : style)
        }
    }
    // MARK: - Live material changes
    func testMaterialSwitchingAndWash() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let root = WindowMaterialSettings()
            .frame(width: 720, height: 140)
            .modifier(MainWindowMaterial())
            .defaultAppStorage(defaults)
        let host = NSHostingView(rootView: root)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 140), styleMask: .titled, backing: .buffered, defer: false)
        window.contentView = host
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(150))
        for style in WindowMaterialStyle.allCases {
            defaults.set(style.rawValue, forKey: WindowMaterialPreferences.styleKey)
            try await Task.sleep(for: .milliseconds(150))
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(backdrops(in: host), style.usesWash && !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency ? 1 : 0)
        }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency else { return }
        try click(window, at: NSPoint(x: 315, y: 93))
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(defaults.string(forKey: WindowMaterialPreferences.styleKey), "Liquid Glass")
        try click(window, at: NSPoint(x: 548, y: 62))
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertGreaterThan(defaults.double(forKey: WindowMaterialPreferences.washKey), 0.45)
        XCTAssertEqual(backdrops(in: host), 1)
    }
    // MARK: - Exercise the visible controls
    private func click(_ window: NSWindow, at point: NSPoint) throws {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            window.sendEvent(event)
        }
    }
    // MARK: - Count background effects
    private func backdrops(in view: NSView) -> Int {
        let effect = view as? NSVisualEffectView
        let matches = effect?.material == .underWindowBackground && effect?.blendingMode == .behindWindow
        return (matches ? 1 : 0) + view.subviews.reduce(0) { $0 + backdrops(in: $1) }
    }
}
// MARK: - Startup access tests
final class StartupAccessTests: XCTestCase {
    // MARK: - Localized permission destinations
    @MainActor
    func testPrivacyPaths() {
        XCTAssertTrue(SystemSettingsHelper.privacyPath(disk: true, languages: ["de-DE"]).hasSuffix("Festplattenvollzugriff"))
        XCTAssertTrue(SystemSettingsHelper.privacyPath(disk: false, languages: ["de-DE"]).hasSuffix("Dateien & Ordner"))
        for language in ["fr", "it", "es", "ru", "ja", "zh-Hans", "pt-BR", "ar"] {
            XCTAssertFalse(SystemSettingsHelper.privacyPath(disk: true, languages: [language]).hasSuffix("Full Disk Access"), language)
        }
    }
    // MARK: - Permission failures and unavailable locations
    func testDeniedAndUnavailableFolders() {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let music = home.appendingPathComponent("Music")
        let safari = home.appendingPathComponent("Library/Safari")
        for code in [ENOENT, ENOTDIR, ETIMEDOUT, EIO, 0] {
            XCTAssertEqual(StartupAccess.check(home: home, tabs: []) { _ in code },
                           StartupAccess(diskDenied: false, foldersDenied: false))
        }
        let result = StartupAccess.check(home: home, tabs: []) { url in
            if url.path == music.path { return EACCES }
            if url.path == safari.path { return EPERM }
            return 0
        }
        XCTAssertTrue(result.diskDenied)
        XCTAssertTrue(result.foldersDenied)
    }
    // MARK: - Cloud accounts and restored tabs
    func testCloudAndSavedFolders() throws {
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let account = home.appendingPathComponent("Library/CloudStorage/OneDrive-Work")
        try fm.createDirectory(at: account, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }
        let folder = home.appendingPathComponent("Documents/Reports")
        let remote = try XCTUnwrap(URL(string: "sftp://example.org/Reports"))
        var paths = [String]()
        let result = StartupAccess.check(home: home, tabs: [folder, folder, remote]) { url in
            paths.append(url.path)
            return url.lastPathComponent == account.lastPathComponent ? EPERM : 0
        }
        XCTAssertFalse(result.diskDenied)
        XCTAssertTrue(result.foldersDenied)
        XCTAssertEqual(paths.filter { $0 == folder.path }.count, 1)
        XCTAssertFalse(paths.contains(remote.path))
        XCTAssertEqual(StartupAccess.directoryError(account), 0)
        XCTAssertEqual(StartupAccess.directoryError(folder), ENOENT)
    }
}
// MARK: - Media process diagnostics tests
@MainActor
final class MediaProcessDiagnosticsTests: XCTestCase {
    // MARK: - FFmpeg progress parsing
    func testFFmpegProgressUsesLatestCompleteTimestamp() {
        let output = "out_time=00:00:02.000000\nprogress=continue\nout_time=00:00:05.000000\nprogress=continue\n"
        XCTAssertEqual(MediaConversionService.ffmpegProgressFraction(from: output, duration: 10), 0.5)
        XCTAssertNil(MediaConversionService.ffmpegProgressFraction(from: "out_time=N/A\n", duration: 10))
        XCTAssertNil(MediaConversionService.ffmpegProgressFraction(from: output, duration: 0))
    }
    // MARK: - GIF clip arguments
    func testGIFFrameExtractionBoundsTheSelectedClip() {
        let source = URL(fileURLWithPath: "/tmp/source.mov")
        let target = URL(fileURLWithPath: "/tmp/frame_%04d.png")
        let arguments = GifSizeGuard.ffmpegFrameExtractArguments(
            source: source, framePattern: target, fps: 10, maxWidth: 600, startSeconds: 4.5, maxDuration: 3
        )
        XCTAssertEqual(Array(arguments.prefix(6)), ["-hide_banner", "-y", "-ss", "4.5", "-i", source.path])
        XCTAssertTrue(arguments.contains("-t"))
        XCTAssertEqual(arguments[arguments.firstIndex(of: "-t")! + 1], "3.0")
    }
    // MARK: - Staged conversion output
    func testStagedOutputKeepsExistingFileUntilInstallation() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let target = directory.appendingPathComponent("output.png")
        let staged = MediaConversionService.shared.stagedOutputURL(for: target)
        try Data("old".utf8).write(to: target)
        try Data("new".utf8).write(to: staged)
        XCTAssertEqual(try Data(contentsOf: target), Data("old".utf8))
        try MediaConversionService.shared.installStagedOutput(staged, at: target, replaceExisting: true)
        XCTAssertEqual(try Data(contentsOf: target), Data("new".utf8))
        XCTAssertFalse(FileManager.default.fileExists(atPath: staged.path))
    }
    // MARK: - Output collision and empty result
    func testUnexpectedCollisionAndEmptyOutputPreserveDestination() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let target = directory.appendingPathComponent("output.png")
        let staged = MediaConversionService.shared.stagedOutputURL(for: target)
        try Data("old".utf8).write(to: target)
        try Data().write(to: staged)
        XCTAssertThrowsError(try MediaConversionService.shared.installStagedOutput(staged, at: target, replaceExisting: true))
        try Data("new".utf8).write(to: staged)
        XCTAssertThrowsError(try MediaConversionService.shared.installStagedOutput(staged, at: target, replaceExisting: false))
        XCTAssertEqual(try Data(contentsOf: target), Data("old".utf8))
    }
    // MARK: - Keep both name
    func testUniqueDestinationSkipsExistingNamesAndTheSource() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let requested = directory.appendingPathComponent("image.png")
        let source = directory.appendingPathComponent("image 2.png")
        try Data("existing".utf8).write(to: requested)
        try Data("source".utf8).write(to: source)
        let unique = try MediaConversionService.shared.uniqueDestination(source: source, requested: requested)
        XCTAssertEqual(unique.lastPathComponent, "image 3.png")
    }
    // MARK: - GIF recovery
    func testGIFRecoveryRestoresBackupAndPreservesConflicts() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let backup = directory.appendingPathComponent("backup.gif")
        let target = directory.appendingPathComponent("target.gif")
        let original = Data("original".utf8)
        try original.write(to: backup)
        MediaConversionService.restoreGIFBackup(backup, target: target)
        XCTAssertEqual(try Data(contentsOf: target), original)
        XCTAssertFalse(FileManager.default.fileExists(atPath: backup.path))
        let preserved = Data("preserved-backup".utf8)
        try preserved.write(to: backup)
        MediaConversionService.restoreGIFBackup(backup, target: target)
        XCTAssertEqual(try Data(contentsOf: target), original)
        XCTAssertEqual(try Data(contentsOf: backup), preserved)
    }
    // MARK: - Destination aliases
    func testRejectsOriginalSymlinkAndHardLink() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("original.gif")
        try Data("source".utf8).write(to: source)
        let symbolic = directory.appendingPathComponent("symbolic.gif")
        let hard = directory.appendingPathComponent("hard.gif")
        try FileManager.default.createSymbolicLink(at: symbolic, withDestinationURL: source)
        try FileManager.default.linkItem(at: source, to: hard)
        for target in [source, symbolic, hard] {
            XCTAssertThrowsError(try MediaConversionService.validateDestination(source: source, target: target))
        }
        XCTAssertNoThrow(try MediaConversionService.validateDestination(source: source, target: directory.appendingPathComponent("new.gif")))
        XCTAssertEqual(try Data(contentsOf: source), Data("source".utf8))
    }
    // MARK: - Final output and failure context
    func testCapturesFinalStderrOnFailure() async {
        do {
            try await MediaConversionService.shared.runProcess(executablePath: "/bin/zsh", arguments: ["-c", "print -nu2 'diagnostic-tail'; exit 7"], panel: .shared)
            XCTFail("Expected exit failure")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("diagnostic-tail"))
            XCTAssertTrue(error.localizedDescription.contains("7"))
        }
    }
    // MARK: - Output draining
    func testDrainsLargeOutputWithBoundedTail() async throws {
        let output = try await MediaConversionService.shared.runProcess(executablePath: "/bin/zsh", arguments: ["-c", "repeat 10000 print -n 'abcdefghij'; print -n 'FINAL'"], panel: .shared)
        XCTAssertEqual(output.utf8.count, 32 * 1024)
        XCTAssertTrue(output.hasSuffix("FINAL"))
    }
    // MARK: - File redirection
    func testRedirectsOutputWithoutPipeWait() async throws {
        let target = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: target) }
        try await MediaConversionService.shared.runProcess(executablePath: "/bin/zsh", arguments: ["-c", "print -n 'file-output'"], panel: .shared, outputFile: target)
        XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), "file-output")
    }
}

// MARK: - HomebrewAccessTests
@MainActor
final class HomebrewAccessTests: XCTestCase {
    // MARK: - Shared Homebrew installation
    func testOwnerAndExistingDownloadLock() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let executable = root.appendingPathComponent("bin/brew").path
        let locks = root.appendingPathComponent("var/homebrew/locks")
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        XCTAssertNil(HomebrewAccess.issue(for: executable))
        try manager.createDirectory(at: locks, withIntermediateDirectories: true)
        XCTAssertNotNil(HomebrewAccess.issue(for: executable, userID: getuid() + 1))
        let file = locks.appendingPathComponent("packages.arm64_golden_gate.jws.json.download.lock")
        try Data().write(to: file)
        try manager.setAttributes([.posixPermissions: 0o400], ofItemAtPath: file.path)
        XCTAssertNotNil(HomebrewAccess.issue(for: executable))
        try manager.removeItem(at: file)
        XCTAssertNil(HomebrewAccess.issue(for: executable))
    }
}
