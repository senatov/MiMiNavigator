// FSEventsDirectoryWatcher.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 27.02.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Top-level directory change detection via FSEventStreamCreate.

import CoreServices
import Darwin
import FileModelKit
import Foundation
import ScannerKit

// MARK: - FSEvents Directory Watcher
final class FSEventsDirectoryWatcher: @unchecked Sendable {
    // MARK: - Directory Patch
    struct DirectoryPatch: Sendable {
        let childCountUpdates: [String: Int]
        let addedOrModified: [CustomFile]
        let removedPaths: [String]
        let watchedPath: String
        let needsFullRescan: Bool
    }

    // MARK: - Event Classification
    private struct EventClassification {
        var directChildren: [String] = []
        var childCountUpdates: [String: Int] = [:]
        var watchedDirectoryChanged = false
    }

    // MARK: - State
    private(set) var watchedPath = ""
    private var streamPath = ""
    private var stream: FSEventStreamRef?
    private let callbackQueue = DispatchQueue(label: "mimi.fsevents", qos: .utility)
    private let onPatch: @Sendable (DirectoryPatch) -> Void
    private var visibilityPolicy = FileScannerVisibilityPolicy(directoryURL: URL(fileURLWithPath: "/"), showHiddenFiles: false)
    private let pendingLock = NSLock()
    private var isStopped = true
    private var pendingGeneration: UInt64 = 0
    private var pendingWork: DispatchWorkItem?
    private var pendingPaths: [String] = []
    private var pendingFlags: [FSEventStreamEventFlags] = []
    private let throttleDelay: TimeInterval = 0.3
    private static let latency: CFTimeInterval = 0.5
    private static let ignoredApplicationRoots: [String] = {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            home.appendingPathComponent("Library/Caches/MiMiNavigator", isDirectory: true).path,
            home.appendingPathComponent("Library/Application Support/MiMiNavigator", isDirectory: true).path,
            home.appendingPathComponent("Library/Containers/Senatov.MiMiNavigator", isDirectory: true).path
        ]
    }()
    private static let resourceKeys: Set<URLResourceKey> = [
        .isDirectoryKey,
        .isSymbolicLinkKey,
        .isAliasFileKey,
        .fileSizeKey,
        .contentModificationDateKey,
        .fileSecurityKey,
        .creationDateKey,
        .contentAccessDateKey,
        .addedToDirectoryDateKey,
        .tagNamesKey
    ]

    // MARK: - Init
    init(onPatch: @escaping @Sendable (DirectoryPatch) -> Void) {
        self.onPatch = onPatch
    }

    // MARK: - Watch
    @discardableResult
    func watch(path: String, showHiddenFiles: Bool) -> Bool {
        stop()
        guard !path.isEmpty else {
            log.warning("[FSEvents] watch called with empty path")
            return false
        }
        watchedPath = path
        // FSEvents reports the filesystem spelling, including /private for /tmp.
        streamPath = path
        if let resolvedPath = realpath(path, nil) {
            streamPath = String(cString: resolvedPath)
            free(resolvedPath)
            if streamPath != path {
                log.debug("[FSEvents] path resolved '\(path)' -> '\(streamPath)'")
            }
        } else {
            log.warning("[FSEvents] realpath failed for '\(path)' using original")
        }
        visibilityPolicy = FileScannerVisibilityPolicy(directoryURL: URL(fileURLWithPath: path), showHiddenFiles: showHiddenFiles)
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        let callback: FSEventStreamCallback = { _, info, eventCount, eventPaths, eventFlags, _ in
            guard let info else { return }
            let watcher = Unmanaged<FSEventsDirectoryWatcher>.fromOpaque(info).takeUnretainedValue()
            let cfPaths = Unmanaged<CFArray>.fromOpaque(eventPaths).takeUnretainedValue()
            guard let paths = cfPaths as? [String] else { return }
            let flags = Array(UnsafeBufferPointer(start: eventFlags, count: eventCount))
            watcher.scheduleHandleEvents(paths: paths, flags: flags)
        }
        let flags = UInt32(
            kFSEventStreamCreateFlagUseCFTypes
                | kFSEventStreamCreateFlagWatchRoot
                | kFSEventStreamCreateFlagFileEvents
        )
        guard let newStream = FSEventStreamCreate(
            kCFAllocatorDefault,
            callback,
            &context,
            [streamPath] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            Self.latency,
            flags
        ) else {
            log.error("[FSEvents] stream creation failed for '\(path)' resolved='\(streamPath)'")
            return false
        }
        FSEventStreamSetDispatchQueue(newStream, callbackQueue)
        pendingLock.withLock { isStopped = false }
        guard FSEventStreamStart(newStream) else {
            pendingLock.withLock { isStopped = true }
            FSEventStreamInvalidate(newStream)
            FSEventStreamRelease(newStream)
            log.error("[FSEvents] stream start failed for '\(path)' resolved='\(streamPath)'")
            return false
        }
        stream = newStream
        log.info("[FSEvents] watching '\(path)' resolved='\(streamPath)' showHidden=\(showHiddenFiles) latency=\(Self.latency)s")
        return true
    }

    // MARK: - Stop
    func stop() {
        pendingLock.withLock {
            isStopped = true
            pendingGeneration &+= 1
            pendingWork?.cancel()
            pendingWork = nil
            pendingPaths.removeAll()
            pendingFlags.removeAll()
        }
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
        log.info("[FSEvents] stopped watching '\(watchedPath)'")
    }

    // MARK: - Schedule Event Handling
    private func scheduleHandleEvents(paths: [String], flags: [FSEventStreamEventFlags]) {
        let work = pendingLock.withLock { () -> DispatchWorkItem? in
            guard !isStopped else { return nil }
            pendingPaths.append(contentsOf: paths)
            pendingFlags.append(contentsOf: flags)
            pendingWork?.cancel()
            pendingGeneration &+= 1
            let generation = pendingGeneration
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                let batch = self.pendingLock.withLock { () -> (paths: [String], flags: [FSEventStreamEventFlags])? in
                    guard !self.isStopped, self.pendingGeneration == generation else { return nil }
                    let batch = (paths: self.pendingPaths, flags: self.pendingFlags)
                    self.pendingPaths.removeAll()
                    self.pendingFlags.removeAll()
                    self.pendingWork = nil
                    return batch
                }
                guard let batch else { return }
                self.handleEvents(paths: batch.paths, flags: batch.flags)
            }
            pendingWork = work
            return work
        }
        guard let work else { return }
        callbackQueue.asyncAfter(deadline: .now() + throttleDelay, execute: work)
    }

    // MARK: - Handle Events
    private func handleEvents(paths: [String], flags: [FSEventStreamEventFlags]) {
        let watched = watchedPath
        if Self.requiresFullRescan(flags) {
            let flagDetails = Self.describeFlags(flags)
            log.warning("[FSEvents] continuity flag received; full rescan for '\(watched)' flags=\(flagDetails) pathCount=\(paths.count)")
            onPatch(makeFullRescanPatch(watchedPath: watched, childCounts: [:]))
            return
        }
        let filtered = filteredEvents(paths: paths, flags: flags, watchedPath: streamPath)
        guard !filtered.paths.isEmpty else {
            log.debug("[FSEvents] all events filtered out watched='\(watched)' originalCount=\(paths.count)")
            return
        }
        var classification = classifyEvents(filtered.paths, watchedPath: streamPath)
        if classification.watchedDirectoryChanged && classification.directChildren.isEmpty {
            log.info("[FSEvents] watched directory changed; full rescan for '\(watched)' childCountUpdates=\(classification.childCountUpdates.count)")
            onPatch(makeFullRescanPatch(watchedPath: watched, childCounts: classification.childCountUpdates))
            return
        }
        guard !classification.directChildren.isEmpty || !classification.childCountUpdates.isEmpty else {
            log.debug("[FSEvents] no direct changes watched='\(watched)' filteredCount=\(filtered.paths.count)")
            return
        }
        log.debug("[FSEvents] patch watched='\(watched)' directChildren=\(classification.directChildren.count) childCountUpdates=\(classification.childCountUpdates.count)")
        let changes = collectDirectChanges(
            classification.directChildren,
            childCounts: &classification.childCountUpdates
        )
        onPatch(DirectoryPatch(
            childCountUpdates: classification.childCountUpdates,
            addedOrModified: changes.added,
            removedPaths: changes.removed,
            watchedPath: watched,
            needsFullRescan: false
        ))
    }

    // MARK: - Describe Flags
    private static func describeFlags(_ flags: [FSEventStreamEventFlags]) -> String {
        var descriptions: [String] = []
        for flag in flags {
            var parts: [String] = []
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagMustScanSubDirs) != 0 { parts.append("MustScanSubDirs") }
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagUserDropped) != 0 { parts.append("UserDropped") }
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagKernelDropped) != 0 { parts.append("KernelDropped") }
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagRootChanged) != 0 { parts.append("RootChanged") }
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagItemCreated) != 0 { parts.append("Created") }
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagItemRemoved) != 0 { parts.append("Removed") }
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagItemModified) != 0 { parts.append("Modified") }
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagItemRenamed) != 0 { parts.append("Renamed") }
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagItemIsDir) != 0 { parts.append("IsDir") }
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagItemIsFile) != 0 { parts.append("IsFile") }
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagItemIsSymlink) != 0 { parts.append("IsSymlink") }
            descriptions.append(parts.isEmpty ? "0x\(String(flag, radix: 16))" : parts.joined(separator: "|"))
        }
        return descriptions.joined(separator: ",")
    }

    // MARK: - Continuity Flags
    static func requiresFullRescan(_ flags: [FSEventStreamEventFlags]) -> Bool {
        let rescanFlags = FSEventStreamEventFlags(
            kFSEventStreamEventFlagMustScanSubDirs
                | kFSEventStreamEventFlagUserDropped
                | kFSEventStreamEventFlagKernelDropped
                | kFSEventStreamEventFlagRootChanged
        )
        return flags.contains { $0 & rescanFlags != 0 }
    }

    // MARK: - Self-Generated Event Filtering
    func filteredEvents(
        paths: [String],
        flags: [FSEventStreamEventFlags],
        watchedPath: String
    ) -> (paths: [String], flags: [FSEventStreamEventFlags]) {
        let browsingApplicationFiles = Self.isIgnoredApplicationPath(watchedPath)
        let ignored = zip(paths, flags).map { path, flag in
            Self.isLogWrite(path, flag) || (!browsingApplicationFiles && Self.isIgnoredApplicationPath(path))
        }
        let containsIgnoredPath = ignored.contains(true)
        var relevantPaths: [String] = []
        var relevantFlags: [FSEventStreamEventFlags] = []
        for (index, (path, flag)) in zip(paths, flags).enumerated() {
            if ignored[index] { continue }
            if containsIgnoredPath && normalizedPath(path) == watchedPath { continue }
            relevantPaths.append(path)
            relevantFlags.append(flag)
        }
        return (relevantPaths, relevantFlags)
    }

    private static let logPaths = Set(AppLogger.protectedLogFileURLs.map(\.path) + [
        AppLogger.tmpLogFileURL.path, "/private/tmp/" + AppLogger.tmpLogFileURL.lastPathComponent
    ])

    // MARK: - Break the feedback loop between log writes and panel refresh logging
    private static func isLogWrite(_ path: String, _ flags: FSEventStreamEventFlags) -> Bool {
        // An append may arrive as Created | Modified even for an existing file.
        return flags & FSEventStreamEventFlags(kFSEventStreamEventFlagItemModified) != 0 && logPaths.contains(path)
    }

    // MARK: - Application directories
    private static func isIgnoredApplicationPath(_ path: String) -> Bool {
        let normalized = path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
        return ignoredApplicationRoots.contains { normalized == $0 || normalized.hasPrefix($0 + "/") }
    }

    // MARK: - Classify Events
    private func classifyEvents(_ paths: [String], watchedPath: String) -> EventClassification {
        var result = EventClassification()
        for path in paths {
            let cleanPath = normalizedPath(path)
            if cleanPath == watchedPath {
                result.watchedDirectoryChanged = true
                continue
            }
            let parent = URL(fileURLWithPath: cleanPath).deletingLastPathComponent().path
            if parent == watchedPath {
                result.directChildren.append(cleanPath)
                continue
            }
            guard let subdirectoryPath = topLevelSubdirectoryPath(for: cleanPath, watchedPath: watchedPath),
                  result.childCountUpdates[subdirectoryPath] == nil,
                  let count = directoryEntryCount(at: subdirectoryPath)
            else {
                continue
            }
            result.childCountUpdates[subdirectoryPath] = count
        }
        return result
    }

    // MARK: - Collect Direct Changes
    private func collectDirectChanges(
        _ paths: [String],
        childCounts: inout [String: Int]
    ) -> (added: [CustomFile], removed: [String]) {
        var added: [CustomFile] = []
        var removed: [String] = []
        var skippedInvisible = 0
        var failedCreation = 0
        for path in paths {
            guard Self.entryExists(at: path) else {
                removed.append(path)
                continue
            }
            let url = URL(fileURLWithPath: path)
            if !visibilityPolicy.includes(url) {
                removed.append(path)
                skippedInvisible += 1
                continue
            }
            if isDirectory(path), let count = directoryEntryCount(at: path) {
                childCounts[path] = count
            }
            if let file = makeCustomFile(url: url) {
                added.append(file)
            } else {
                failedCreation += 1
                log.warning("[FSEvents] failed to create CustomFile for '\(path)'")
            }
        }
        if skippedInvisible > 0 || failedCreation > 0 {
            log.debug("[FSEvents] collectDirectChanges total=\(paths.count) added=\(added.count) removed=\(removed.count) skippedInvisible=\(skippedInvisible) failedCreation=\(failedCreation)")
        }
        return (added, removed)
    }

    // MARK: - Entry Existence
    static func entryExists(at path: String) -> Bool {
        FileManager.default.fileExists(atPath: path)
            || (try? FileManager.default.destinationOfSymbolicLink(atPath: path)) != nil
    }

    // MARK: - Make Custom File
    private func makeCustomFile(url: URL) -> CustomFile? {
        if let values = try? url.resourceValues(forKeys: Self.resourceKeys) {
            return CustomFile(url: url, resourceValues: values, includeFinderMetadata: true)
        }
        log.debug("[FSEvents] makeCustomFile resourceValues failed path='\(url.path)' trying fallback")
        guard !isDirectory(url.path) else {
            log.warning("[FSEvents] makeCustomFile failed for directory path='\(url.path)'")
            return nil
        }
        return CustomFile(name: url.lastPathComponent, path: url.path)
    }

    // MARK: - Full Rescan Patch
    private func makeFullRescanPatch(
        watchedPath: String,
        childCounts: [String: Int]
    ) -> DirectoryPatch {
        DirectoryPatch(
            childCountUpdates: childCounts,
            addedOrModified: [],
            removedPaths: [],
            watchedPath: watchedPath,
            needsFullRescan: true
        )
    }

    // MARK: - Top-Level Subdirectory Path
    private func topLevelSubdirectoryPath(for path: String, watchedPath: String) -> String? {
        let prefix = watchedPath.hasSuffix("/") ? watchedPath : watchedPath + "/"
        guard path.hasPrefix(prefix) else { return nil }
        let relativePath = String(path.dropFirst(prefix.count))
        guard let separator = relativePath.firstIndex(of: "/") else { return nil }
        let name = String(relativePath[..<separator])
        return (watchedPath as NSString).appendingPathComponent(name)
    }

    // MARK: - Directory Entry Count
    private func directoryEntryCount(at path: String) -> Int? {
        let url = URL(fileURLWithPath: path)
        return try? url.resourceValues(forKeys: [.directoryEntryCountKey]).directoryEntryCount
    }

    // MARK: - Directory Check
    private func isDirectory(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
            && isDirectory.boolValue
    }

    // MARK: - Normalize Path
    private func normalizedPath(_ path: String) -> String {
        path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }

    deinit {
        stop()
    }
}
