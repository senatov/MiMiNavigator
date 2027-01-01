// DirSizeCalculator.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 11.03.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Pre-scans items to determine total size, file count, depth, and builds flat list.
//   Top-level items scan in parallel (up to 8 workers); optional live progress callback
//   reports files/bytes found so the panel can show real numbers during the scan.

import Foundation

// MARK: - Scan Result
/// Pre-scan result used for strategy selection and progress tracking
struct DirScanResult: Sendable {
    let totalBytes: Int64
    let fileCount: Int
    let maxDepth: Int
    let maxFileSize: Int64
    /// Flat list of all leaf files with relative paths and sizes
    let flatList: [FileEntry]

    struct FileEntry: Sendable {
        let url: URL
        let relativePath: String
        let size: Int64
        let isDirectory: Bool
    }
}

// MARK: - Scan Progress
/// Live scan counters reported while the pre-scan runs.
struct ScanProgress: Sendable {
    let files: Int
    let bytes: Int64
    let currentPath: String
}

// MARK: - Scan Counter
/// Thread-safe accumulator that fires the progress callback at most ~4 times per second.
private final class ScanCounter: @unchecked Sendable {
    private let lock = NSLock()
    private let onProgress: (@Sendable (ScanProgress) -> Void)?
    private var files = 0
    private var bytes: Int64 = 0
    private var lastFire = Date.distantPast
    private let fireInterval: TimeInterval = 0.25

    init(onProgress: (@Sendable (ScanProgress) -> Void)?) {
        self.onProgress = onProgress
    }

    func add(files: Int, bytes: Int64, currentPath: String) {
        lock.lock()
        self.files += files
        self.bytes += bytes
        let now = Date()
        let shouldFire = onProgress != nil && now.timeIntervalSince(lastFire) >= fireInterval
        if shouldFire { lastFire = now }
        let snapshot = ScanProgress(files: self.files, bytes: self.bytes, currentPath: currentPath)
        lock.unlock()
        if shouldFire, let onProgress { onProgress(snapshot) }
    }

    func flush(currentPath: String) {
        add(files: 0, bytes: 0, currentPath: currentPath)
    }
}

// MARK: - Directory Size Calculator
enum DirSizeCalculator {
    private struct ScanAccumulator {
        var totalBytes: Int64 = 0
        var fileCount = 0
        var maxDepth = 0
        var maxFileSize: Int64 = 0
        var flatList: [DirScanResult.FileEntry] = []

        func toResult() -> DirScanResult {
            DirScanResult(
                totalBytes: totalBytes, fileCount: fileCount, maxDepth: maxDepth,
                maxFileSize: maxFileSize, flatList: flatList)
        }
    }

    private static let maxScanWorkers = 8

    /// Scan a list of items (files and/or directories) and produce a flat manifest.
    /// Top-level items are scanned in parallel (up to 8 workers); onProgress fires ~4x/sec
    /// with live counters so the panel can show real numbers during long scans.
    static func scan(
        _ items: [URL],
        fm: FileManager = .default,
        onProgress: (@Sendable (ScanProgress) -> Void)? = nil,
        isCancelled: (@Sendable () -> Bool)? = nil
    ) async -> DirScanResult {
        guard !items.isEmpty else { return ScanAccumulator().toResult() }
        let fileManager = SendableFileManager(fm)
        let counter = ScanCounter(onProgress: onProgress)
        let cancelChecker = isCancelled ?? { false }
        let workerCount = min(items.count, maxScanWorkers)
        let chunkSize = (items.count + workerCount - 1) / workerCount
        var collected: [(Int, DirScanResult)] = []
        await withTaskGroup(of: (Int, DirScanResult).self) { group in
            for worker in 0..<workerCount {
                let start = worker * chunkSize
                let end = min(start + chunkSize, items.count)
                guard start < end else { continue }
                let chunk = Array(items[start..<end])
                let fmBox = fileManager
                let counterBox = counter
                group.addTask(priority: .userInitiated) {
                    var acc = ScanAccumulator()
                    for item in chunk {
                        if cancelChecker() { break }
                        scanItem(item, fm: fmBox.value, counter: counterBox, isCancelled: cancelChecker, result: &acc)
                    }
                    return (worker, acc.toResult())
                }
            }
            for await partial in group { collected.append(partial) }
        }
        var merged = ScanAccumulator()
        for (_, partial) in collected.sorted(by: { $0.0 < $1.0 }) {
            merged.totalBytes += partial.totalBytes
            merged.fileCount += partial.fileCount
            merged.maxDepth = max(merged.maxDepth, partial.maxDepth)
            merged.maxFileSize = max(merged.maxFileSize, partial.maxFileSize)
            merged.flatList.append(contentsOf: partial.flatList)
        }
        if let last = items.last { counter.flush(currentPath: last.path) }
        log.debug("[DirScanCalc] \(merged.fileCount) files, \(merged.totalBytes) bytes, depth=\(merged.maxDepth), maxFile=\(merged.maxFileSize)")
        return merged.toResult()
    }

    // MARK: - Single Item

    private static func scanItem(_ item: URL, fm: FileManager, counter: ScanCounter, isCancelled: @Sendable () -> Bool = { false }, result: inout ScanAccumulator) {
        guard !isServiceMetadataItem(item) else {
            log.debug("[DirScanCalc] skip service metadata: \(item.path)")
            return
        }
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: item.path, isDirectory: &isDir) else { return }

        if isDir.boolValue {
            // .app / .framework / .bundle — treat as opaque file, don't recurse
            if isPackage(at: item, fm: fm) {
                let size = directoryTotalSize(at: item, fm: fm)
                result.totalBytes += size
                result.fileCount += 1
                result.maxFileSize = max(result.maxFileSize, size)
                result.flatList.append(
                    .init(url: item, relativePath: item.lastPathComponent, size: size, isDirectory: false))
                counter.add(files: 1, bytes: size, currentPath: item.path)
            } else {
                // add root dir itself so createDirectoryStructure() can mkdir it
                result.flatList.append(
                    .init(url: item, relativePath: item.lastPathComponent, size: 0, isDirectory: true))
                scanDirectory(at: item, baseURL: item.deletingLastPathComponent(), depth: 0, fm: fm, counter: counter, isCancelled: isCancelled, result: &result)
            }
        } else {
            let size = fileSize(at: item, fm: fm)
            result.totalBytes += size
            result.fileCount += 1
            result.maxFileSize = max(result.maxFileSize, size)
            result.flatList.append(
                .init(url: item, relativePath: item.lastPathComponent, size: size, isDirectory: false))
            counter.add(files: 1, bytes: size, currentPath: item.path)
        }
    }

    // MARK: - Directory Walk

    private static func scanDirectory(
        at dirURL: URL,
        baseURL: URL,
        depth: Int,
        fm: FileManager,
        counter: ScanCounter,
        isCancelled: @Sendable () -> Bool = { false },
        result: inout ScanAccumulator
    ) {
        result.maxDepth = max(result.maxDepth, depth)
        guard
            let enumerator = fm.enumerator(
                at: dirURL,
                includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey],
                options: []
            )
        else {
            log.warning("[DirScanCalc] can't enumerate: \(dirURL.path)")
            return
        }
        var pendingFiles = 0
        var pendingBytes: Int64 = 0
        var sinceCancelCheck = 0
        for case let fileURL as URL in enumerator {
            sinceCancelCheck += 1
            if sinceCancelCheck >= 256 {
                sinceCancelCheck = 0
                if isCancelled() {
                    if pendingFiles > 0 { counter.add(files: pendingFiles, bytes: pendingBytes, currentPath: fileURL.path) }
                    log.info("[DirScanCalc] scan cancelled at \(dirURL.path)")
                    return
                }
            }
            if isServiceMetadataItem(fileURL) {
                enumerator.skipDescendants()
                log.debug("[DirScanCalc] skip service metadata: \(fileURL.path)")
                continue
            }
            do {
                let vals = try fileURL.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey, .isPackageKey])
                let isDir = vals.isDirectory ?? false
                let isPkg = vals.isPackage ?? false

                if isDir && isPkg {
                    // Package (.app, .framework, .bundle) — opaque, don't recurse
                    enumerator.skipDescendants()
                    let size = directoryTotalSize(at: fileURL, fm: fm)
                    result.totalBytes += size
                    result.fileCount += 1
                    result.maxFileSize = max(result.maxFileSize, size)
                    let relPath = relativePath(of: fileURL, base: baseURL)
                    result.flatList.append(.init(url: fileURL, relativePath: relPath, size: size, isDirectory: false))
                    pendingFiles += 1
                    pendingBytes += size
                } else if isDir {
                    let relPath = relativePath(of: fileURL, base: baseURL)
                    result.flatList.append(.init(url: fileURL, relativePath: relPath, size: 0, isDirectory: true))
                } else {
                    let size = Int64(vals.fileSize ?? 0)
                    result.totalBytes += size
                    result.fileCount += 1
                    result.maxFileSize = max(result.maxFileSize, size)
                    let relPath = relativePath(of: fileURL, base: baseURL)
                    result.flatList.append(.init(url: fileURL, relativePath: relPath, size: size, isDirectory: false))
                    pendingFiles += 1
                    pendingBytes += size
                }
                if pendingFiles >= 256 {
                    counter.add(files: pendingFiles, bytes: pendingBytes, currentPath: fileURL.path)
                    pendingFiles = 0
                    pendingBytes = 0
                }
            } catch {
                log.warning("[DirScanCalc] skip: \(fileURL.path) — \(error.localizedDescription)")
            }
        }
        if pendingFiles > 0 {
            counter.add(files: pendingFiles, bytes: pendingBytes, currentPath: dirURL.path)
        }
    }

    // MARK: - Private

    private static func fileSize(at url: URL, fm: FileManager) -> Int64 {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize else {
            log.debug("[DirSizeCalculator] fileSize failed path='\(url.path)'")
            return 0
        }
        return Int64(size)
    }

    private static func isServiceMetadataItem(_ url: URL) -> Bool {
        let name = url.lastPathComponent
        if name.hasPrefix("._") { return true }
        return serviceMetadataNames.contains(name)
    }

    private static let serviceMetadataNames: Set<String> = [
        ".DS_Store",
        ".localized",
        ".fseventsd",
        ".Spotlight-V100",
        ".TemporaryItems",
        ".Trashes",
        ".DocumentRevisions-V100",
        ".apdisk"
    ]

    private static func isPackage(at url: URL, fm: FileManager) -> Bool {
        guard let result = try? url.resourceValues(forKeys: [.isPackageKey]).isPackage else {
            log.debug("[DirSizeCalculator] isPackage failed path='\(url.path)'")
            return false
        }
        return result
    }

    /// Total size of all files inside a package/directory (for progress estimation)
    private static func directoryTotalSize(at dirURL: URL, fm: FileManager) -> Int64 {
        guard let enumerator = fm.enumerator(
                at: dirURL,
                includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey],
                options: []
        ) else {
            log.debug("[DirSizeCalculator] enumerator creation failed path='\(dirURL.path)'")
            return 0
        }
        var total: Int64 = 0
        var failedCount = 0
        for case let fileURL as URL in enumerator {
            if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(size)
            } else {
                failedCount += 1
            }
        }
        if failedCount > 0 {
            log.debug("[DirSizeCalculator] directoryTotalSize path='\(dirURL.path)' failedEntries=\(failedCount)")
        }
        return total
    }

    private static func relativePath(of url: URL, base: URL) -> String {
        let fullPath = url.standardizedFileURL.path
        let basePath = base.standardizedFileURL.path
        if fullPath.hasPrefix(basePath) {
            let rel = String(fullPath.dropFirst(basePath.count))
            return rel.hasPrefix("/") ? String(rel.dropFirst()) : rel
        }
        return url.lastPathComponent
    }
}

// MARK: - Sendable File Manager
private struct SendableFileManager: @unchecked Sendable {
    let value: FileManager
    init(_ value: FileManager) {
        self.value = value
    }
}
