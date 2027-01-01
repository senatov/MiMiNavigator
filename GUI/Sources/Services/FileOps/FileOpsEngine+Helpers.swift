// FileOpsEngine+Helpers.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 14.05.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Shared helpers — progress panel, size calc, directory utils.

import Foundation

// MARK: - Panel & Progress Helpers

extension FileOpsEngine {

    func createProgress(items: [URL], type: FileOpType, destination: URL?) -> FileOpProgress {
        let progress = FileOpProgress(totalFiles: items.count, totalBytes: 0, type: type, destination: destination)
        progress.sourceShortDescription = shortSourceDescription(items: items, type: type)
        return progress
    }

    // MARK: - Source Label

    /// Short source label for copy/move progress: «volume/top-dir» style, so the
    /// panel shows where the data comes from without a full path. Delete has no
    /// meaningful source direction and gets no label.
    func shortSourceDescription(items: [URL], type: FileOpType) -> String? {
        guard type == .copy || type == .move, let first = items.first else { return nil }
        var root = first.path
        if items.count == 1 {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: root, isDirectory: &isDir), !isDir.boolValue {
                root = (root as NSString).deletingLastPathComponent
            }
        } else {
            root = commonPathPrefix(items.map { $0.path })
        }
        let label = middleTruncate(volumeRelativePath(root))
        return label.isEmpty ? nil : label
    }

    private func commonPathPrefix(_ paths: [String]) -> String {
        guard var prefix = paths.first else { return "" }
        for path in paths.dropFirst() {
            while prefix != "/" && path != prefix && !path.hasPrefix(prefix + "/") {
                prefix = (prefix as NSString).deletingLastPathComponent
            }
        }
        return prefix
    }

    func showPanel(progress: FileOpProgress, itemCount: Int, operation: String = "items") {
        log.info("[FileOpsEngine] showing ProgressPanel for \(itemCount) \(operation)")
        progress.usesProgressPanel = true
        let sourcePrefix = progress.sourceShortDescription.map { " · \($0)" } ?? ""
        panel.show(
            icon: progress.operationType.systemImage,
            title: progress.operationType.title,
            status: "\(itemCount) item(s)\(sourcePrefix) → \(panel.abbreviatePath(progress.destinationURL?.path ?? ""))",
            cancelHandler: { progress.cancel() }
        )
        if progress.showsProgressBar {
            panel.updateProgress(nil)
        } else {
            panel.hideProgress()
        }
    }



    func isDirectory(url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        if fm.fileExists(atPath: url.path, isDirectory: &isDirectory) {
            return isDirectory.boolValue
        }
        let result = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
        if !result {
            log.debug("[FileOpsEngine] isDirectory fallback failed path='\(url.path)'")
        }
        return result
    }



    func fileSize(url: URL) -> Int64 {
        // `.fileSizeKey` is undefined for directories. Delete progress falls
        // back to item counts for them; recursive byte scans belong to planning.
        if isDirectory(url: url) { return 0 }
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize else {
            log.warning("[FileOpsEngine] fileSize failed path='\(url.path)' returning 0")
            return 0
        }
        return Int64(size)
    }



    func calculateTotalSize(items: [URL]) -> Int64 {
        items.reduce(0) { $0 + fileSize(url: $1) }
    }

    func availableSpace(at destination: URL) async -> Int64? {
        await Task.detached(priority: .utility) {
            guard let attributes = try? FileManager.default.attributesOfFileSystem(forPath: destination.path),
                  let freeBytes = attributes[.systemFreeSize] as? NSNumber else {
                log.warning("[FileOpsEngine] availableSpace failed path='\(destination.path)'")
                return nil
            }
            return freeBytes.int64Value
        }.value
    }

    /// Read-only destination volumes (NTFS via fskit always mounts read-only)
    /// must fail fast with a clear error instead of thousands of per-file failures.
    func destinationIsReadOnly(_ destination: URL) -> Bool {
        guard let vals = try? destination.resourceValues(forKeys: [.volumeIsReadOnlyKey]) else { return false }
        return vals.volumeIsReadOnly == true
    }

    // MARK: - Immutable Flag Handling

    /// External media: removable, ejectable, or read-only volumes. Their drivers
    /// (fskit/NTFS, degraded USB media) may hang on libcopyfile quarantine
    /// syscalls and impose uchg flags, so copies from them get defensive
    /// treatment: streaming I/O, lower parallelism, and flag stripping.
    nonisolated static func isExternalVolume(_ url: URL) -> Bool {
        guard let vals = try? url.resourceValues(forKeys: [.volumeIsRemovableKey, .volumeIsEjectableKey, .volumeIsReadOnlyKey]) else { return false }
        return vals.volumeIsRemovable == true || vals.volumeIsEjectable == true || vals.volumeIsReadOnly == true
    }

    /// External source volumes impose flags on copied items: NTFS via fskit maps
    /// the read-only attribute to uchg, and removable media may carry user-set
    /// locks. copyItem preserves those flags, making copies undeletable even for
    /// their owner. Policy: flags must not follow items arriving from external
    /// media — clear uchg on the target, recursively, after every copy or move.
    nonisolated static func clearExternalSourceFlags(source: URL, target: URL) {
        guard isExternalVolume(source) else { return }
        clearImmutableFlagRecursively(at: target)
    }

    nonisolated static func clearImmutableFlagRecursively(at url: URL) {
        clearImmutableFlag(at: url)
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else { return }
        guard let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil) else { return }
        for case let child as URL in enumerator {
            clearImmutableFlag(at: child)
        }
    }

    nonisolated static func clearImmutableFlag(at url: URL) {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              (attrs[.immutable] as? NSNumber)?.boolValue == true else { return }
        try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: url.path)
    }



    func executeOpaqueDirectory(
        source: URL,
        target: URL,
        size: Int64,
        operation: FileOpType,
        progress: FileOpProgress
    ) async -> Bool {
        let result = await Task.detached(priority: .userInitiated) {
            Self.performIO(from: source, to: target, operation: operation)
        }.value
        if result.succeeded {
            if operation == .copy { progress.recordCompletedTransfer(from: source, to: target) }
            progress.fileCompleted(name: source.lastPathComponent, success: true)
            progress.add(bytes: max(size, result.bytes))
            return true
        }
        if let diagnostic = result.diagnostic {
            recordFailure(diagnostic, progress: progress)
        }
        return false
    }
}

// MARK: - Path Label Helpers

/// Volume-first relative path: «Untitled/dir/sub» for /Volumes paths,
/// full component path otherwise.
func volumeRelativePath(_ path: String) -> String {
    let comps = (path as NSString).pathComponents.filter { $0 != "/" }
    if path.hasPrefix("/Volumes/"), comps.count > 1 {
        return comps.dropFirst().joined(separator: "/")
    }
    return comps.joined(separator: "/")
}

/// Middle truncation preserving both ends: «Untitled/abc/cde…/.git/aaa».
func middleTruncate(_ text: String, maxLength: Int = 56) -> String {
    guard text.count > maxLength else { return text }
    let head = maxLength * 2 / 3
    return String(text.prefix(head)) + "…" + String(text.suffix(maxLength - 1 - head))
}

// MARK: - Cleanup & Error Reporting

extension FileOpsEngine {

    func recordFailure(_ diagnostic: FileOperationDiagnosticInfo, progress: FileOpProgress) {
        let fileName = URL(fileURLWithPath: diagnostic.path).lastPathComponent
        let details = diagnostic.details.replacingOccurrences(of: "\n", with: " | ")
        progress.fileCompleted(
            name: fileName,
            success: false,
            error: "\(diagnostic.progressMessage) — \(details)",
            sourcePath: diagnostic.path
        )
        log.error("[FileOpsEngine] \(diagnostic.details.replacingOccurrences(of: "\n", with: " | "))")
    }



    func cleanupEmptyDirs(plan: FileOpPlan) {
        var removedCount = 0
        var failedCount = 0
        plan.flatList.filter(\.isDirectory)
            .sorted { $0.relativePath.components(separatedBy: "/").count > $1.relativePath.components(separatedBy: "/").count }
            .forEach { entry in
                let contents = (try? fm.contentsOfDirectory(atPath: entry.url.path)) ?? []
                if contents.isEmpty {
                    do {
                        try fm.removeItem(at: entry.url)
                        removedCount += 1
                    } catch {
                        failedCount += 1
                        log.warning("[FileOpsEngine] cleanupEmptyDirs failed path='\(entry.url.path)' error=\(error.localizedDescription)")
                    }
                }
            }
        if removedCount > 0 || failedCount > 0 {
            log.info("[FileOpsEngine] cleanupEmptyDirs removed=\(removedCount) failed=\(failedCount)")
        }
    }
}
