import FileModelKit

// MARK: - Events received during a directory scan
extension FSEventsDirectoryWatcher.DirectoryPatch {
    // MARK: - Keep the latest change per path and preserve lost-event signals
    func mergingEarlier(_ earlier: Self?) -> Self {
        guard let earlier, earlier.watchedPath == watchedPath else { return self }
        if needsFullRescan || earlier.needsFullRescan {
            return Self(childCountUpdates: [:], addedOrModified: [], removedPaths: [], watchedPath: watchedPath, needsFullRescan: true)
        }
        let replaced = Set(removedPaths).union(addedOrModified.map(\.pathStr))
        var counts = earlier.childCountUpdates.filter { !replaced.contains($0.key) }
        counts.merge(childCountUpdates) { _, latest in latest }
        return Self(
            childCountUpdates: counts,
            addedOrModified: earlier.addedOrModified.filter { !replaced.contains($0.pathStr) } + addedOrModified,
            removedPaths: earlier.removedPaths.filter { !replaced.contains($0) } + removedPaths,
            watchedPath: watchedPath,
            needsFullRescan: false
        )
    }
}
