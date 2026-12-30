// DirSizeCalculator.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 11.03.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Pre-scans items to determine total size, file count, depth, and builds flat list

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

// MARK: - Directory Size Calculator
enum DirSizeCalculator {
    private struct ScanAccumulator {
        var totalBytes: Int64 = 0
        var fileCount = 0
        var maxDepth = 0
        var maxFileSize: Int64 = 0
        var flatList: [DirScanResult.FileEntry] = []
    }

    /// Scan a list of items (files and/or directories) and produce a flat manifest.
    /// Runs on a background thread — safe to call from MainActor.
    static func scan(_ items: [URL], fm: FileManager = .default) async -> DirScanResult {
        let itemsCopy = items
        let fileManager = SendableFileManager(fm)
        return
            await Task.detached(priority: .userInitiated) {
                performScan(itemsCopy, fm: fileManager.value)
            }
            .value
    }

    /// Pure synchronous scan — no captured mutable state, safe for Sendable closure.
    private static func performScan(_ items: [URL], fm: FileManager) -> DirScanResult {
        var result = ScanAccumulator()
        for item in items {
            guard !isServiceMetadataItem(item) else {
                log.debug("[DirScanCalc] skip service metadata: \(item.path)")
                continue
            }
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: item.path, isDirectory: &isDir) else { continue }

            if isDir.boolValue {
                // .app / .framework / .bundle — treat as opaque file, don't recurse
                if isPackage(at: item, fm: fm) {
                    let size = directoryTotalSize(at: item, fm: fm)
                    result.totalBytes += size
                    result.fileCount += 1
                    result.maxFileSize = max(result.maxFileSize, size)
                    result.flatList.append(
                        .init(
                            url: item,
                            relativePath: item.lastPathComponent,
                            size: size,
                            isDirectory: false
                        ))
                } else {
                    // add root dir itself so createDirectoryStructure() can mkdir it
                    result.flatList.append(
                        .init(
                            url: item,
                            relativePath: item.lastPathComponent,
                            size: 0,
                            isDirectory: true
                        ))
                    scanDirectory(
                        at: item,
                        baseURL: item.deletingLastPathComponent(),
                        depth: 0,
                        fm: fm,
                        result: &result
                    )
                }
            } else {
                let size = fileSize(at: item, fm: fm)
                result.totalBytes += size
                result.fileCount += 1
                result.maxFileSize = max(result.maxFileSize, size)
                result.flatList.append(
                    .init(
                        url: item,
                        relativePath: item.lastPathComponent,
                        size: size,
                        isDirectory: false
                    ))
            }
        }

        log.debug("[DirScanCalc] \(result.fileCount) files, \(result.totalBytes) bytes, depth=\(result.maxDepth), maxFile=\(result.maxFileSize)")
        return DirScanResult(
            totalBytes: result.totalBytes,
            fileCount: result.fileCount,
            maxDepth: result.maxDepth,
            maxFileSize: result.maxFileSize,
            flatList: result.flatList
        )
    }

    // MARK: - Private

    private static func scanDirectory(
        at dirURL: URL,
        baseURL: URL,
        depth: Int,
        fm: FileManager,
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

        for case let fileURL as URL in enumerator {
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
                }
            } catch {
                log.warning("[DirScanCalc] skip: \(fileURL.path) — \(error.localizedDescription)")
            }
        }
    }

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
