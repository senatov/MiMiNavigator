import Foundation

// MARK: - DirectorySizeTarget
nonisolated enum DirectorySizeTarget {
    // MARK: - Resolve display names and firmlinks away from the UI
    @concurrent static func resolve(_ url: URL, name: String) async -> URL {
        let target = url.resolvingSymlinksInPath().standardizedFileURL
        let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !label.isEmpty, label != ".", label != "..", !label.contains("/"),
              url.lastPathComponent != name, target.lastPathComponent != label else { return target }
        if let values = try? target.resourceValues(forKeys: [.nameKey, .localizedNameKey, .volumeNameKey]),
           [values.name, values.localizedName, values.volumeName].contains(label) { return target }
        let candidate = target.appendingPathComponent(label, isDirectory: true)
        var directory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: candidate.path, isDirectory: &directory), directory.boolValue else { return target }
        return candidate.resolvingSymlinksInPath().standardizedFileURL
    }

    // MARK: - Expensive Root Policy Off Main
    @concurrent static func isExpensiveAutomaticRoot(_ url: URL) async -> Bool {
        let path = url.resolvingSymlinksInPath().standardizedFileURL.path
        return DirectorySizeService.isExpensiveAutomaticRoot(resolvedPath: path)
    }

    // MARK: - Check one entry instead of repeating an unbounded recursive scan
    @concurrent static func isEmpty(_ url: URL) async -> Bool {
        guard let directory = opendir(url.path) else { return false }
        defer { closedir(directory) }
        while true {
            errno = 0
            guard let entry = readdir(directory) else { return errno == 0 }
            let name = withUnsafeBytes(of: entry.pointee.d_name) { String(decoding: $0.prefix(Int(entry.pointee.d_namlen)), as: UTF8.self) }
            if name != "." && name != ".." { return false }
        }
    }

    // MARK: - Probe only when fallback cannot confirm a size
    @concurrent static func isUnreadable(_ url: URL) async -> Bool {
        !FileManager.default.isReadableFile(atPath: url.path)
    }
}
