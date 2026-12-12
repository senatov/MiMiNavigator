import AppKit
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
