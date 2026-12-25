import FileModelKit
import SwiftUI

// MARK: - Visible Tree Row
struct DirectoryTreeItem: Identifiable {
    let file: CustomFile
    let depth: Int
    var id: String { file.id }
}

// MARK: - Panel Tree State
@MainActor @Observable
final class DirectoryTreeModel {
    let owner = UUID()
    private(set) var rows: [DirectoryTreeItem] = []
    private(set) var expanded = Set<String>()
    private(set) var errors: [String: String] = [:]
    private(set) var loading = Set<String>()
    var position = ScrollPosition(idType: String.self)
    var pageSize = 20
    private var roots: [CustomFile] = []
    private var children: [String: [CustomFile]] = [:]
    private var path: String?
    private var initial = true
    private var tasks: [String: Task<Void, Never>] = [:]

    // MARK: - Empty Folder
    func isEmpty(_ file: CustomFile) -> Bool {
        children[file.pathStr]?.isEmpty == true
    }

    // MARK: - Cancel Outstanding Reads
    func cancel() {
        for task in tasks.values { task.cancel() }
        tasks.removeAll()
        loading.removeAll()
    }

    // MARK: - Synchronize Root Listing
    func update(_ files: [CustomFile], path: String, local: Bool, state: AppState) {
        cancel()
        if path != self.path {
            self.path = path
            expanded.removeAll()
            children.removeAll()
            errors.removeAll()
            initial = true
        }
        roots = files
        rebuild()
        guard local, !files.isEmpty else { return }
        if initial {
            initial = false
            if files.count <= 60 { load(files, mode: .initial, state: state) }
        } else {
            let folders = rows.map(\.file).filter { expanded.contains($0.pathStr) }
            if !folders.isEmpty { load(folders, mode: .refresh, state: state) }
        }
    }

    // MARK: - User Disclosure
    func toggle(_ file: CustomFile, recursive: Bool, state: AppState) {
        tasks.removeValue(forKey: "")?.cancel()
        let key = file.pathStr
        if expanded.contains(key) {
            let prefix = key + "/"
            for pending in Array(tasks.keys) where pending.hasPrefix(prefix) || pending == key {
                tasks.removeValue(forKey: pending)?.cancel()
                loading.remove(pending)
            }
            expanded.remove(key)
            children[key] = nil
            if recursive {
                expanded = expanded.filter { !$0.hasPrefix(prefix) }
                children = children.filter { !$0.key.hasPrefix(prefix) && $0.key != key }
                errors = errors.filter { !$0.key.hasPrefix(prefix) }
            }
            rebuild()
        } else {
            load([file], mode: recursive ? .subtree : .single, state: state)
        }
    }

    // MARK: - Load Branch
    private func load(_ files: [CustomFile], mode: DirectoryTreeLoader.Mode, state: AppState) {
        let key = mode == .initial || mode == .refresh ? "" : files[0].pathStr
        guard tasks[key] == nil else { return }
        if !key.isEmpty { loading.insert(key) }
        let hidden = state.showHiddenFilesSnapshot()
        tasks[key] = Task { [weak self, weak state] in
            let result = await DirectoryTreeLoader.read(files, mode: mode, hidden: hidden)
            guard !Task.isCancelled, let self, let state else { return }
            tasks[key] = nil
            loading.remove(key)
            for (path, message) in result.failures {
                errors[path] = message
                children[path] = nil
                expanded.remove(path)
            }
            for (path, items) in result.children {
                errors[path] = nil
                children[path] = state.applySorting(items)
                if items.isEmpty {
                    expanded.remove(path)
                } else {
                    expanded.insert(path)
                }
            }
            rebuild()
        }
    }

    // MARK: - Sort Loaded Branches
    func sort(using state: AppState) {
        children = children.mapValues { state.applySorting($0) }
        rebuild()
    }

    // MARK: - Flatten Visible Rows
    private func rebuild() {
        var visible: [DirectoryTreeItem] = []
        var seen = Set<String>()
        var pending = roots.reversed().map { DirectoryTreeItem(file: $0, depth: 0) }
        while let row = pending.popLast() {
            guard seen.insert(row.id).inserted else { continue }
            visible.append(row)
            let key = row.file.pathStr
            guard expanded.contains(key), let nested = children[key] else { continue }
            for child in nested.reversed() {
                pending.append(DirectoryTreeItem(file: child, depth: row.depth + 1))
            }
        }
        rows = visible
    }

    // MARK: - Navigate Visible Rows
    func register(in state: AppState, panel: FavPanelSide) {
        let select: (Int) -> Void = { [weak self, weak state] index in
            guard let self, let state, self.rows.indices.contains(index) else { return }
            let file = self.rows[index].file
            state.select(file, on: panel)
            self.position.scrollTo(id: file.id)
        }
        let move: (Int) -> Void = { [weak self, weak state] delta in
            guard let self, let state else { return }
            let current = state.panel(panel).selectedFile
            let index = self.rows.firstIndex { $0.id == current?.id }
            if delta < 0, (index ?? 0) == 0, state.selectKeyboardParent(on: panel) { return }
            select(index.map { min(self.rows.count - 1, max(0, $0 + delta)) } ?? 0)
        }
        state.navigationCallbacks[panel] = PanelNavigationCallbacks(
            ownerID: owner, moveUp: { move(-1) }, moveDown: { move(1) },
            pageUp: { [weak self] in move(-(self?.pageSize ?? 1)) },
            pageDown: { [weak self] in move(self?.pageSize ?? 1) },
            jumpToFirst: { select(0) },
            jumpToLast: { [weak self] in select((self?.rows.count ?? 0) - 1) })
    }
}
