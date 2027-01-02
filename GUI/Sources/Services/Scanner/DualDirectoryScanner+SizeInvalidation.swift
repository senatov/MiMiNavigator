// MiMiNavigator
//
// Description: Keeps recursive directory sizes coherent with filesystem patches.

import FileModelKit
import Foundation

// MARK: - Directory Size Invalidation
extension DualDirectoryScanner {
    func invalidateDirectorySizes(
        for patch: FSEventsDirectoryWatcher.DirectoryPatch,
        includeWatchedRoot: Bool = false
    ) async {
        var paths = Set(patch.addedOrModified.map(\.pathStr))
        paths.formUnion(patch.removedPaths)
        paths.formUnion(patch.childCountUpdates.keys)
        if includeWatchedRoot || paths.isEmpty { paths.insert(patch.watchedPath) }
        guard !paths.isEmpty else { return }
        await clearVisibleDirectorySizes(changedPaths: paths) { changed, row in
            changed == row || changed.hasPrefix(row + "/")
        }
        let urls = paths.map { URL(fileURLWithPath: $0) }
        await DirectorySizeService.shared.invalidateCache(affectedBy: urls)
    }

    // MARK: - Current Panel Invalidation
    func invalidateCurrentPanelDirectorySizes() async {
        let panelURLs = await currentPanelURLs()
        let localURLs = [panelURLs.left, panelURLs.right].filter(\.isFileURL)
        for url in localURLs {
            await invalidatePanelDirectorySizes(at: url.path)
        }
    }

    // MARK: - Single Panel Invalidation
    func invalidatePanelDirectorySizes(at path: String) async {
        let url = URL(fileURLWithPath: path)
        let roots = Set([DirectorySizeRevisionStore.key(url.path)])
        await clearVisibleDirectorySizes(changedPaths: roots) { root, row in
            row == root || row.hasPrefix(root + "/")
        }
        await DirectorySizeService.shared.invalidateCache(affectedBy: [url])
    }

    // MARK: - Apply Child Count Updates
    func applyChildCountUpdates(_ childUpdates: [String: Int], to files: [CustomFile]) async {
        let invalidatedPaths = await MainActor.run { () -> Set<String> in
            var paths: Set<String> = []
            for (path, count) in childUpdates {
                let updatedPath = DirectorySizeRevisionStore.key(path)
                if let index = files.firstIndex(where: {
                    DirectorySizeRevisionStore.key($0.pathStr) == updatedPath
                }) {
                    let file = files[index]
                    file.cachedChildCount = count
                    Self.clearCachedDirectorySize(on: file)
                    paths.insert(file.pathStr)
                }
            }
            return paths
        }
        guard !invalidatedPaths.isEmpty else { return }
        await appState.directorySizeRevisions.bump(for: invalidatedPaths)
    }

    // MARK: - Visible Row Invalidation
    private func clearVisibleDirectorySizes(
        changedPaths: Set<String>,
        isAffected: (String, String) -> Bool
    ) async {
        let normalizedChanges = Set(changedPaths.map { DirectorySizeRevisionStore.key($0) })
        guard !normalizedChanges.isEmpty else { return }
        for side in [FavPanelSide.left, .right] {
            let files = await displayedFilesBinding(for: side)
            let affected = files.filter { file in
                guard file.isDirectory || file.isSymbolicDirectory else { return false }
                let rowPath = DirectorySizeRevisionStore.key(file.pathStr)
                return normalizedChanges.contains { isAffected($0, rowPath) }
            }
            await MainActor.run {
                for file in affected {
                    Self.clearCachedDirectorySize(on: file)
                }
            }
        }
    }

    // MARK: - Clear Row Size
    nonisolated static func clearCachedDirectorySize(on file: CustomFile) {
        file.cachedDirectorySize = nil
        file.cachedShallowSize = nil
        file.sizeIsExact = false
        file.sizeCalculationStarted = false
    }
}
