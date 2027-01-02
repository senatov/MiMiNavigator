//
// Description: Keeps recursive directory sizes coherent with filesystem patches.

import FileModelKit
import Foundation

// MARK: - Directory Size Invalidation
extension DualDirectoryScanner {
    func invalidateDirectorySizes(
        for patch: FSEventsDirectoryWatcher.DirectoryPatch,
        includeWatchedRoot: Bool = false,
        throttle: Bool = true
    ) async {
        var paths = Set(patch.addedOrModified.map(\.pathStr))
        paths.formUnion(patch.removedPaths)
        paths.formUnion(patch.childCountUpdates.keys)
        if includeWatchedRoot || paths.isEmpty { paths.insert(patch.watchedPath) }
        guard !paths.isEmpty else { return }
        let affectedRows = await markVisibleDirectorySizesStale(changedPaths: paths) { changed, row in
            changed == row || changed.hasPrefix(row + "/")
        }
        let urls = paths.map { URL(fileURLWithPath: $0) }
        await DirectorySizeService.shared.invalidateCache(affectedBy: urls, throttle: throttle)
        let removedURLs = patch.removedPaths.map { URL(fileURLWithPath: $0) }
        await DirectorySizeService.shared.removePersistentCache(affectedBy: removedURLs)
        let removedPaths = Set(patch.removedPaths.map { DirectorySizeRevisionStore.key($0) })
        let refreshRows = affectedRows.filter { !removedPaths.contains(DirectorySizeRevisionStore.key($0)) }
        await updateRefreshSchedule(for: refreshRows, throttle: throttle)
    }

    // MARK: - Current Panel Invalidation
    func invalidateCurrentPanelDirectorySizes(throttle: Bool = true) async {
        let panelURLs = await currentPanelURLs()
        let localURLs = [panelURLs.left, panelURLs.right].filter(\.isFileURL)
        for url in localURLs {
            await invalidatePanelDirectorySizes(at: url.path, throttle: throttle)
        }
    }

    // MARK: - Single Panel Invalidation
    func invalidatePanelDirectorySizes(at path: String, throttle: Bool = true) async {
        let url = URL(fileURLWithPath: path)
        let roots = Set([DirectorySizeRevisionStore.key(url.path)])
        let affectedRows = await markVisibleDirectorySizesStale(changedPaths: roots) { root, row in
            row == root || row.hasPrefix(root + "/")
        }
        await DirectorySizeService.shared.invalidateCache(affectedBy: [url], throttle: throttle)
        let refreshPaths = affectedRows.isEmpty ? roots : affectedRows
        await updateRefreshSchedule(for: refreshPaths, throttle: throttle)
    }

    // MARK: - Refresh Schedule
    private func updateRefreshSchedule(for paths: Set<String>, throttle: Bool) async {
        guard !paths.isEmpty else { return }
        if throttle {
            await DirectorySizeService.shared.noteEventActivity(for: paths)
            let interval = await DirectorySizeService.shared.refreshScheduleInterval(for: paths)
            await appState.directorySizeRevisions.scheduleBump(for: paths, after: interval)
        } else {
            await appState.directorySizeRevisions.bump(for: paths)
        }
    }

    // MARK: - Apply Child Count Updates
    func applyChildCountUpdates(_ childUpdates: [String: Int], to files: [CustomFile]) async {
        await MainActor.run {
            for (path, count) in childUpdates {
                let updatedPath = DirectorySizeRevisionStore.key(path)
                guard let file = files.first(where: {
                    DirectorySizeRevisionStore.key($0.pathStr) == updatedPath
                }) else { continue }
                file.cachedChildCount = count
                Self.markCachedDirectorySizeStale(on: file)
            }
        }
    }

    // MARK: - Visible Row Invalidation
    private func markVisibleDirectorySizesStale(
        changedPaths: Set<String>,
        isAffected: (String, String) -> Bool
    ) async -> Set<String> {
        let normalizedChanges = Set(changedPaths.map { DirectorySizeRevisionStore.key($0) })
        guard !normalizedChanges.isEmpty else { return [] }
        var affectedPaths: Set<String> = []
        for side in [FavPanelSide.left, .right] {
            let files = await displayedFilesBinding(for: side)
            let affected = files.filter { file in
                guard file.isDirectory || file.isSymbolicDirectory else { return false }
                let rowPath = DirectorySizeRevisionStore.key(file.pathStr)
                return normalizedChanges.contains { isAffected($0, rowPath) }
            }
            let paths = await MainActor.run { () -> Set<String> in
                var paths: Set<String> = []
                for file in affected {
                    Self.markCachedDirectorySizeStale(on: file)
                    paths.insert(file.pathStr)
                }
                return paths
            }
            affectedPaths.formUnion(paths)
        }
        return affectedPaths
    }

    // MARK: - Mark Row Size Stale
    nonisolated static func markCachedDirectorySizeStale(on file: CustomFile) {
        file.setDirectorySizeExact(false)
        file.sizeCalculationStarted = false
    }
}
