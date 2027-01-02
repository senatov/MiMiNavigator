import ArchiveKit
import FileModelKit
import SwiftUI

// MARK: - Inspect existing archives
struct ArchiveInspection: View {
    let files: [CustomFile]

    static func supports(_ files: [CustomFile]) -> Bool {
        !files.isEmpty && files.allSatisfy {
            !$0.isDirectory && !$0.isSymbolicDirectory && $0.urlValue.isFileURL && ArchiveFormatDetector.detect(url: $0.urlValue) != nil
        }
    }

    var body: some View {
        Button(contextTitle: files.count == 1 ? "Verify Archive" : "Verify Archives", systemImage: "checkmark.shield") {
            let urls = files.map(\.urlValue)
            Task { await Self.verify(urls) }
        }
        Button(contextTitle: "Archive Information", systemImage: "info.circle") {
            let urls = files.map(\.urlValue)
            Task {
                let report = await Task.detached(priority: .utility) {
                    urls.map(Self.information).joined(separator: "\n\n")
                }.value
                _ = FileTools.report("Archive Information", report)
            }
        }
    }

    // MARK: - Inspect headers without extracting
    nonisolated static func information(_ url: URL) -> String {
        do {
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            let format = try ArchiveFormatDetector.detectVerified(url: url)
            return "\(url.path)\n\(format.displayName) · \(size.formatted()) bytes\n\(format.isSingleCompressedFile ? "Single stream" : "Container")"
        } catch { return "\(url.path)\n\(error.localizedDescription)" }
    }

    // MARK: - Test each archive independently
    private static func verify(_ urls: [URL]) async {
        guard let lease = ProgressOperationGate.shared.acquire("archive-verify") else { return }
        defer { ProgressOperationGate.shared.release(lease) }
        let progress = ProgressPanel.shared
        let handle = ActiveArchiveProcess()
        progress.show(title: "Verify Archive", status: "Preparing…", operationKey: "archive-verify", cancelHandler: { handle.terminate() })
        var failures = 0
        for (index, url) in urls.enumerated() {
            if progress.isCancelled { break }
            progress.updateStatus("[\(index + 1)/\(urls.count)] \(url.lastPathComponent)")
            do {
                let format = try await Task.detached { try ArchiveFormatDetector.detectVerified(url: url) }.value
                let policy = UserPreferences.shared.archiveVerification(for: format)
                let encrypted = await Task.detached { ArchiveEncryptionDetector.isEncrypted(url: url) == true }.value
                try handle.checkCancellation()
                var password: String?
                if encrypted {
                    guard let input = await ErrorAlertService.promptSecureText(title: "Archive Password", message: url.lastPathComponent)
                    else { throw CancellationError() }
                    password = input
                }
                try await testCopy(url, format: format, policy: policy, password: password, handle: handle)
                progress.appendLog("Verified: \(url.path)")
            } catch is CancellationError {
                progress.finish(success: false, message: "Cancelled", autoClose: false)
                return
            } catch {
                failures += 1
                progress.appendLog("\(url.path) — \(error.localizedDescription)")
            }
        }
        let cancelled = progress.isCancelled || Task.isCancelled
        let message = cancelled ? "Cancelled" : failures == 0 ? "Verified \(urls.count) archive(s)" : "\(failures) of \(urls.count) failed"
        progress.finish(success: !cancelled && failures == 0, message: message, autoClose: false)
    }

    // MARK: - Isolate source files from writable output checks and custom tools
    @concurrent static func testCopy(
        _ url: URL, format: ArchiveFormat, policy: ArchiveVerification, password: String?, handle: ActiveArchiveProcess
    ) async throws {
        try handle.checkCancellation()
        let manager = FileManager.default
        let source = url.resolvingSymlinksInPath()
        let before = try manager.attributesOfItem(atPath: source.path)
        guard before[.type] as? FileAttributeType == .typeRegular else { throw CocoaError(.fileReadUnsupportedScheme) }
        let directory = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? manager.removeItem(at: directory) }
        let copy = directory.appendingPathComponent(url.lastPathComponent)
        try manager.copyItem(at: source, to: copy)
        guard try manager.attributesOfItem(atPath: copy.path)[.type] as? FileAttributeType == .typeRegular else {
            throw ArchiveManagerError.invalidArchive("Expected a regular file")
        }
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: copy.path)
        try await policy.verify(copy, format: format, password: password, handle: handle)
        let after = try manager.attributesOfItem(atPath: source.path)
        for key in [FileAttributeKey.systemFileNumber, .size, .modificationDate] {
            guard let value = before[key] as? NSObject, value.isEqual(after[key]) else {
                throw ArchiveManagerError.verificationFailed("Archive changed during verification")
            }
        }
    }
}
