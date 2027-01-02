// DualDirectoryScanner+SizeInvalidation.swift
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
        guard batchMutationDepth == 0 else { return }
        var paths = Set(patch.addedOrModified.map(\.pathStr))
        paths.formUnion(patch.removedPaths)
        paths.formUnion(patch.childCountUpdates.keys)
        if includeWatchedRoot || paths.isEmpty { paths.insert(patch.watchedPath) }
        guard !paths.isEmpty else { return }
        let urls = paths.map { URL(fileURLWithPath: $0) }
        await DirectorySizeService.shared.invalidateCache(affectedBy: urls)
    }

    func invalidateCurrentPanelDirectorySizes() async {
        let panelURLs = await currentPanelURLs()
        let localURLs = [panelURLs.left, panelURLs.right].filter(\.isFileURL)
        await DirectorySizeService.shared.invalidateCache(affectedBy: localURLs)
    }
}
