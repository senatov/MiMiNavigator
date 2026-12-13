import FileModelKit
import Foundation

// MARK: - Directory Tree Loader
nonisolated struct DirectoryTreeLoader {
    // MARK: - Branch Read Mode
    enum Mode: Sendable { case initial, single, subtree, refresh }
    var children: [String: [CustomFile]] = [:]
    var failures: [String: String] = [:]

    // MARK: - Read Local Branches
    @concurrent
    static func read(_ roots: [CustomFile], mode: Mode, hidden: Bool) async -> Self {
        var result = Self()
        var pending = roots.reversed().map { ($0, 0) }
        var remaining = mode == .initial ? 240 : (mode == .subtree ? 5000 : Int.max)
        var visited = Set<String>()
        while let (folder, depth) = pending.popLast() {
            if Task.isCancelled || remaining <= 0 { break }
            guard folder.urlValue.isFileURL, !folder.isParentEntry, folder.nameStr != "..",
                  folder.isDirectory || folder.isSymbolicDirectory else { continue }
            if mode == .initial || mode == .subtree {
                guard !folder.isSymbolicLink || (mode == .subtree && depth == 0),
                      visited.insert(folder.urlValue.resolvingSymlinksInPath().path).inserted else { continue }
            }
            do {
                let urls = try FileManager.default.contentsOfDirectory(
                    at: folder.urlValue, includingPropertiesForKeys: nil, options: hidden ? [] : [.skipsHiddenFiles])
                if mode == .initial && urls.count > min(remaining, 80) { continue }
                if depth > 0 && urls.count > remaining { continue }
                var files: [CustomFile] = []
                for url in urls {
                    if Task.isCancelled { return Self() }
                    files.append(CustomFile(path: url.path))
                }
                result.children[folder.pathStr] = files
                remaining -= max(1, files.count)
                if mode == .subtree || (mode == .initial && depth == 0) {
                    for child in files.reversed() where child.isDirectory && !child.isSymbolicLink {
                        pending.append((child, depth + 1))
                    }
                }
            } catch {
                result.failures[folder.pathStr] = error.localizedDescription
            }
        }
        return result
    }
}
