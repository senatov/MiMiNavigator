// FileRow+SizeCalculation.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 23.10.2024.
// Copyright © 2024-2026 Senatov. All rights reserved.
// Description: Directory/symlink size calculation logic extracted from FileRow.
//              Phase 1 (shallow estimate) + Phase 2 (full recursive) + fallback scan.
//              Pure business logic — no SwiftUI Views.

import FileModelKit
import Foundation

// MARK: - Size Calculation Logic
extension FileRow {

    private var isMountedVolumeDirectory: Bool {
        let path = file.urlValue.path
        return path.hasPrefix("/Volumes/") && path != "/Volumes"
    }

    // MARK: - Directory size task orchestration
    func runDirectorySizeTask() async {
        let fileURL = file.urlValue
        guard !appState.isTerminating, !Task.isCancelled else { return }
        let initialSizeVersion = file.sizeVersion
        let initialChildCount = file.cachedChildCount
        defer {
            if !Task.isCancelled && !appState.isTerminating {
                appState.directoryMetadataChanged(on: panelSide, size: initialSizeVersion != file.sizeVersion,
                                                  children: initialChildCount != file.cachedChildCount)
            }
        }
        if AppState.isRemotePath(fileURL) {
            log.debug("[FileRow] Skipping remote directory size calculation for '\(file.nameStr)' path='\(fileURL.path)'")
            file.cachedDirectorySize = nil
            file.cachedShallowSize = nil
            file.sizeIsExact = false
            return
        }

        if AppState.isAppManagedNetworkMountPath(fileURL) {
            await runAppManagedMountMetadataTask(for: fileURL)
            return
        }

        if isMountedVolumeDirectory {
            log.debug("[FileRow] Skipping mounted volume directory size for '\(file.nameStr)' path='\(fileURL.path)'")
            file.cachedDirectorySize = DirectorySizeService.unavailableSize
            file.cachedShallowSize = nil
            file.sizeIsExact = false
            return
        }

        if DirectorySizeService.isExpensiveAutomaticRoot(fileURL) {
            log.info("[FileRow] Skipping automatic size calculation for expensive root '\(fileURL.path)'")
            file.cachedDirectorySize = DirectorySizeService.unavailableSize
            file.cachedShallowSize = nil
            file.sizeIsExact = false
            return
        }

        // Skip known special / virtual directories to avoid useless scans and permission errors
        if shouldSkipSizeCalculation(fileURL) {
            log.debug("[FileRow] Skipping size calculation for special directory '\(file.nameStr)' path='\(fileURL.path)'")
            file.cachedDirectorySize = DirectorySizeService.unavailableSize
            file.sizeIsExact = false
            file.securityState = .restricted
            return
        }

        if file.cachedDirectorySize == DirectorySizeService.unavailableSize {
            log.debug("[FileRow] Skip - size unavailable already confirmed for '\(file.nameStr)'")
            file.sizeIsExact = false
            return
        }

        if file.sizeIsExact { return }
        // The size service shares in-flight scans. A recycled row must be able to rejoin one.
        let targetURL = await DirectorySizeTarget.resolve(fileURL, name: file.nameStr)
        guard !Task.isCancelled else { return }
        await withTaskGroup(of: Void.self) { group in
            group.addTask(priority: .utility) {
                await self.performPhase1Shallow(for: targetURL)
            }
            group.addTask(priority: .utility) {
                await self.performPhase2FullSize(for: targetURL)
            }
            for await _ in group {}
        }
    }

    // MARK: - Phase 1: shallow directory size (fast estimate)
    private func performPhase1Shallow(for url: URL) async {
        if file.cachedShallowSize != nil { return }
        if file.sizeIsExact { return }
        let timeoutMs: UInt64 = 120
        let shallowOpt = await DirectorySizeService.shared.shallowSize(for: url, timeoutMilliseconds: timeoutMs)
        guard !Task.isCancelled, !file.sizeIsExact, file.cachedDirectorySize == nil else { return }
        guard let shallow = shallowOpt else {
            log.debug("[FileRow] Phase 1 skipped for '\(file.nameStr)' (timeout=\(timeoutMs)ms)")
            return
        }
        if shallow == 0, hasNonZeroChildCountHint() || file.isSymbolicDirectory || isLikelyVirtualDirectory(url) {
            log.debug("[FileRow] Phase 1 produced 0 for '\(file.nameStr)' but looks non-empty — not showing estimate")
            return
        }
        file.cachedShallowSize = shallow
    }

    // MARK: - Phase 2: full recursive directory size
    private func performPhase2FullSize(for url: URL) async {
        let result = await DirectorySizeService.shared.requestSizeResult(for: url)
        if Task.isCancelled || result.isCancelled {
            return
        }
        if result.isBudgetExceeded {
            file.cachedDirectorySize = DirectorySizeService.unavailableSize
            file.sizeIsExact = false
            file.securityState = .normal
            log.info("[FileRow] size unavailable after scan budget path='\(url.path)'; fallback skipped")
            return
        }
        let size = result.size
        if size == DirectorySizeService.unavailableSize {
            let shouldFallback = hasNonZeroChildCountHint() || file.isSymbolicDirectory || isLikelyVirtualDirectory(url)
            if shouldFallback {
                log.debug("[FileRow] Phase 2 unavailable for '\(file.nameStr)' — running fallback scan")
                let fallback = await fallbackDirectoryScanAsync(url: url)
                guard !Task.isCancelled else { return }
                if fallback == DirectorySizeService.unavailableSize {
                    file.cachedDirectorySize = DirectorySizeService.unavailableSize
                    file.sizeIsExact = false
                    log.info("[FileRow] Phase 2 fallback reached its scan budget for '\(file.nameStr)'")
                    return
                }
                file.cachedDirectorySize = fallback
                file.sizeIsExact = fallback > 0
                log.info("[FileRow] Phase 2 complete (fallback): '\(file.nameStr)' size=\(fallback)")
                return
            } else {
                log.warning("[FileRow] Phase 2 unavailable for '\(file.nameStr)' — marking as restricted (🔒)")

                // Mark as inaccessible instead of pretending size exists
                file.cachedDirectorySize = nil
                file.sizeIsExact = false
                file.securityState = .restricted

                return
            }
        }
        let finalSize = size
        if finalSize == 0 {
            let shallow = file.cachedShallowSize ?? 0
            let looksVirtual = file.isSymbolicDirectory || isLikelyVirtualDirectory(url)
            let provenEmpty = await DirectorySizeTarget.isEmpty(url)
            guard !Task.isCancelled else { return }
            let hasChildrenHint = hasNonZeroChildCountHint()
            // Treat system-like folders as suspicious (macOS lies with 0 sometimes)
            let isSystemLike = shouldSkipSizeCalculation(url)
            let shouldFallback = (shallow > 0) || hasChildrenHint || looksVirtual || isSystemLike || !provenEmpty

            if shouldFallback {
                let fallback = await fallbackDirectoryScanAsync(url: url)
                guard !Task.isCancelled else { return }
                if fallback == DirectorySizeService.unavailableSize {
                    file.cachedDirectorySize = DirectorySizeService.unavailableSize
                    file.sizeIsExact = false
                    file.securityState = .normal
                    log.info("[FileRow] Phase 2 fallback reached its scan budget for '\(file.nameStr)'")
                } else if fallback > 0 {
                    file.cachedDirectorySize = fallback
                    file.sizeIsExact = true
                    file.securityState = .normal
                    log.info("[FileRow] Phase 2 recovered via fallback: '\(file.nameStr)' size=\(fallback)")
                } else if await DirectorySizeTarget.isUnreadable(url) {
                    file.cachedDirectorySize = nil
                    file.sizeIsExact = false
                    file.securityState = .restricted
                    log.warning(
                        "[FileRow] Phase 2 fallback failed for '\(file.nameStr)' and root path is unreadable → marking as restricted (🔒)"
                    )
                } else if file.isSymbolicDirectory || isLikelyVirtualDirectory(url) {
                    file.cachedDirectorySize = DirectorySizeService.unavailableSize
                    file.sizeIsExact = false
                    file.securityState = .normal
                    log.info(
                        "[FileRow] Phase 2 could not determine size for cloud/symlink directory '\(file.nameStr)' — caching size as unavailable"
                    )
                } else {
                    file.cachedDirectorySize = 0
                    file.sizeIsExact = true
                    file.securityState = .normal
                    log.info("[FileRow] Phase 2 confirmed zero size for '\(file.nameStr)' after fallback")
                }

                return
            }
        }
        file.cachedDirectorySize = finalSize
        file.sizeIsExact = true
        file.securityState = .normal
        log.info("[FileRow] Phase 2 complete: '\(file.nameStr)' size=\(finalSize)")
    }

    // MARK: - Child count hint
    private func hasNonZeroChildCountHint() -> Bool {
        guard let count = file.childCount else { return false }
        return count > 0
    }

    // MARK: - Cloud directories
    private func isLikelyVirtualDirectory(_ url: URL) -> Bool {
        let p = url.path
        if p.contains("/Library/CloudStorage/") { return true }
        if p.contains("/Library/Mobile Documents/") { return true }
        if p.contains("OneDrive") { return true }
        if p.contains("ProtonDrive") { return true }
        return false
    }

    // MARK: - Detect directories where size calculation should be skipped (system / virtual / restricted)
    private func shouldSkipSizeCalculation(_ url: URL) -> Bool {
        // Remote URLs (sftp:// ftp://) — FileManager can't resolve, skip immediately
        if AppState.isRemotePath(url) { return true }
        if AppState.isAppManagedNetworkMountPath(url) { return true }
        // Remote paths stored as local paths (e.g. "/pub", "/pub/docs") with no host prefix
        // When the panel is showing remote content these paths have no leading real filesystem component
        if let scheme = url.scheme, scheme != "file" { return true }
        let path = url.path
        // macOS restricted or special directories
        if path.hasSuffix("/.Trash") { return true }
        if path.contains("/.Trashes") { return true }
        if path.contains("/Cryptexes") { return true }

        // Mounted volume roots under /Volumes are expensive and pointless to size-scan.
        // Example: /Volumes/Harddisk should open instantly and must not trigger a root-size walk.
        if isMountedVolumeRoot(path) {
            return true
        }

        // Protected / heavy system roots
        let systemRoots: [String] = [
            "/System",
            "/private/var/db",
            "/private/var/run",
            "/private/var/tmp",
            "/private/var/folders",
            "/private/var/protected",
            "/usr/lib",
            "/usr/share",
            "/Volumes/Preboot",
            "/Volumes/VM",
        ]
        for root in systemRoots {
            if path == root || path.hasPrefix(root + "/") {
                return true
            }
        }
        return false
    }

    private func isMountedVolumeRoot(_ path: String) -> Bool {
        let normalized = NSString(string: path).standardizingPath
        guard normalized.hasPrefix("/Volumes/"), normalized != "/Volumes" else { return false }
        return normalized.split(separator: "/").count == 2
    }
}
