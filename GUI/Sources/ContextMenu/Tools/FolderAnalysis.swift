import SwiftUI

// MARK: - FolderAnalysis
struct FolderAnalysis: View {
    @Environment(AppState.self) private var state
    let directory: URL
    var body: some View {
        Button(contextTitle: "Disk Usage…", systemImage: "chart.pie") { analyze(false) }
        if directory.path != "/" {
            Button(contextTitle: "Flatten Folder…", systemImage: "square.stack.3d.down.right") { analyze(true) }
        }
    }

    // MARK: - Analyze
    private func analyze(_ flatten: Bool) {
        let root = directory
        Task {
            do {
                let plan = try await Task.detached(priority: .utility) { try FolderPlan(root, flatten: flatten) }.value
                if !flatten {
                    _ = FileTools.report("Disk Usage — \(root.lastPathComponent)", plan.usage)
                    return
                }
                guard !plan.moves.isEmpty else {
                    ErrorAlertService.show(title: "Flatten Folder", message: "No nested files to move.")
                    return
                }
                guard FileTools.report("Move \(plan.moves.count) files into \(root.lastPathComponent)?", plan.preview, action: "Move Files") else { return }
                let result = await Task.detached { plan.execute() }.value
                FileShelf.shared.relocate(result.completed.map { ($0.source, $0.target) })
                let steps = result.completed.reversed().map { OperationHistory.Step($0.target, $0.source) }
                _ = OperationHistory.shared.register("Flatten Folder", steps) {
                    Task { await FileTools.refresh(state) }
                }
                await FileTools.refresh(state)
                if let failure = result.error { ErrorAlertService.show(title: "Flatten Folder", message: failure) }
            } catch { NSApp.presentError(error) }
        }
    }
}

// MARK: - FolderPlan
nonisolated struct FolderPlan {
    // MARK: - Move
    struct Move {
        let source: URL
        let target: URL
        let id: OperationHistory.FileIdentity?
    }
    var moves: [Move] = []
    var sizes: [String: Int64] = [:]
    var usage: String {
        let total = sizes.values.reduce(0, +)
        let rows = sizes.sorted { $0.value > $1.value }.map { name, size in
            let percent = Double(size) / Double(max(total, 1))
            let bar = String(repeating: "▰", count: Int(20 * percent))
            return "\(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))  \(Int(percent * 100))%  \(bar)  \(name)"
        }
        return "Allocated: \(ByteCountFormatter.string(fromByteCount: total, countStyle: .file))\n\n" + rows.joined(separator: "\n")
    }
    var preview: String {
        "Hidden files, links and packages are skipped. Empty folders are retained for Undo.\n\n" +
            moves.map { "\($0.source.path) → \($0.target.lastPathComponent)" }.joined(separator: "\n")
    }

    // MARK: - Scan
    init(_ root: URL, flatten: Bool) throws {
        let fm = FileManager.default
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey, .isRegularFileKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        let info = try root.resourceValues(forKeys: keys)
        guard info.isDirectory == true, !flatten || (info.isPackage != true && info.isSymbolicLink != true && root.path != "/") else { throw CocoaError(.fileReadNoPermission) }
        var reserved = Set(try fm.contentsOfDirectory(atPath: root.path).map { $0.lowercased() })
        var failure: Error?
        guard let walker = fm.enumerator(at: root, includingPropertiesForKeys: Array(keys), options: flatten ? [.skipsHiddenFiles, .skipsPackageDescendants] : [], errorHandler: { _, error in
            failure = error
            return false
        }) else { throw CocoaError(.fileReadNoPermission) }
        var group = ""
        for case let url as URL in walker {
            if walker.level == 1 { group = url.lastPathComponent }
            let values = try url.resourceValues(forKeys: keys)
            guard values.isSymbolicLink != true, values.isRegularFile == true else { continue }
            if !flatten {
                sizes[group, default: 0] += Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
                continue
            }
            guard walker.level > 1 else { continue }
            var name = url.lastPathComponent
            var number = 2
            while !reserved.insert(name.lowercased()).inserted {
                let ext = url.pathExtension.isEmpty ? "" : "." + url.pathExtension
                name = url.deletingPathExtension().lastPathComponent + " (\(number))" + ext
                number += 1
            }
            moves.append(Move(source: url, target: root.appendingPathComponent(name), id: OperationHistory.FileIdentity(url)))
        }
        if let failure { throw failure }
    }

    // MARK: - Execute
    func execute() -> (completed: [Move], error: String?) {
        var completed: [Move] = []
        do {
            for move in moves {
                guard let id = move.id, OperationHistory.FileIdentity(move.source) == id else { throw CocoaError(.fileReadUnknown) }
                try FileManager.default.moveItem(at: move.source, to: move.target)
                completed.append(move)
            }
            return (completed, nil)
        } catch { return (completed, "Moved \(completed.count) of \(moves.count). \(error.localizedDescription)") }
    }
}
