import SwiftUI
import FileModelKit

// MARK: - FileShelf
@MainActor @Observable final class FileShelf {
    static let shared = FileShelf()
    var presented: FavPanelSide?
    private let defaults: UserDefaults
    private(set) var urls: [URL] {
        didSet { defaults.set(urls.map(\.path), forKey: "shelf.paths") }
    }

    // MARK: - Restore
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        urls = (defaults.stringArray(forKey: "shelf.paths") ?? []).map { URL(fileURLWithPath: $0) }
    }

    // MARK: - Add
    func add(_ items: [URL]) {
        var seen = Set(urls.map(\.path))
        urls += items.map(\.standardizedFileURL).filter { seen.insert($0.path).inserted }
    }

    // MARK: - Remove
    func remove(_ items: Set<URL>) {
        urls.removeAll { items.contains($0) }
        if urls.isEmpty { presented = nil }
    }

    // MARK: - Follow successful file changes
    func relocate(_ pairs: [(URL, URL)]) {
        guard !urls.isEmpty else { return }
        var changes: [String: URL] = [:]
        for (old, new) in pairs { changes[old.standardizedFileURL.path] = new }
        guard urls.contains(where: { changes[$0.path] != nil }) else { return }
        var seen = Set<String>()
        urls = urls.map { changes[$0.path] ?? $0 }.filter { seen.insert($0.path).inserted }
    }

    // MARK: - Transfer
    func transfer(_ items: [URL], to directory: URL, move: Bool, panel: FavPanelSide, state: AppState) {
        guard !items.isEmpty, FileTools.valid(items, directory) else { return }
        guard items.allSatisfy({ FileManager.default.fileExists(atPath: $0.path) }) else {
            ErrorAlertService.show(title: "Shelf", message: "Some items are unavailable. Remove missing items or reconnect their volume.")
            return
        }
        let paths = Set(items.map { $0.resolvingSymlinksInPath().path })
        guard paths.count == items.count, items.allSatisfy({ item in
            var parent = item.resolvingSymlinksInPath().deletingLastPathComponent()
            while parent.path != "/" && !parent.path.isEmpty {
                if paths.contains(parent.path) { return false }
                parent.deleteLastPathComponent()
            }
            return true
        }) else {
            ErrorAlertService.show(title: "Shelf", message: "Select either a folder or its contents.")
            return
        }
        let files = items.map { CustomFile(path: $0.path) }
        presented = nil
        if move {
            BatchOpsCoord.shared.executeMove(files: files, destination: directory, sourcePanel: panel, appState: state)
        } else {
            BatchOpsCoord.shared.executeCopy(files: files, destination: directory, sourcePanel: panel, appState: state)
        }
    }
}

// MARK: - Shelf Command
/// Add-to-Shelf button, or the full Shelf submenu when the shelf is non-empty.
struct ShelfCommand: View {
    let files: [CustomFile]
    let panel: FavPanelSide
    let directory: URL

    var body: some View {
        let urls = files.map(\.urlValue)
        if FileShelf.shared.urls.isEmpty {
            Button(contextTitle: "Add to Shelf", systemImage: "tray.and.arrow.down") { FileShelf.shared.add(urls) }
        } else {
            Menu(contextTitle: "Shelf (\(FileShelf.shared.urls.count))", systemImage: "tray.full") {
                Button("Add to Shelf") { FileShelf.shared.add(urls) }
                ShelfActions(panel: panel, directory: directory)
            }
        }
    }
}

// MARK: - ShelfActions
struct ShelfActions: View {
    @Environment(AppState.self) private var state
    let panel: FavPanelSide
    let directory: URL
    private let shelf = FileShelf.shared
    var body: some View {
        if !shelf.urls.isEmpty {
            Button("Show Shelf") {
                state.focusedPanel = panel
                shelf.presented = panel
            }
            Button("Copy All Here") { shelf.transfer(shelf.urls, to: directory, move: false, panel: panel, state: state) }
            Button("Move All Here") { shelf.transfer(shelf.urls, to: directory, move: true, panel: panel, state: state) }
            Button("Clear Shelf") { shelf.remove(Set(shelf.urls)) }
        }
    }
}

// MARK: - ShelfTab
struct ShelfTab: View {
    @Environment(AppState.self) private var state
    let panel: FavPanelSide
    private let shelf = FileShelf.shared
    var body: some View {
        if !shelf.urls.isEmpty {
            Button {
                state.focusedPanel = panel
                shelf.presented = shelf.presented == panel ? nil : panel
            } label: {
                Label("\(shelf.urls.count)", systemImage: "tray.full")
            }
            .help("Shelf (\(shelf.urls.count))")
            .accessibilityLabel("Shelf (\(shelf.urls.count))")
            .tint(shelf.presented == panel ? Color.accentColor : Color.secondary)
            .onChange(of: state.tabManager(for: panel).activeTabID) {
                if shelf.presented == panel { shelf.presented = nil }
            }
        }
    }
}

// MARK: - ShelfBrowser
struct ShelfBrowser: View {
    @Environment(AppState.self) private var state
    @State private var selection: Set<URL> = []
    let panel: FavPanelSide
    private let shelf = FileShelf.shared
    var body: some View {
        let items = shelf.urls.filter { selection.isEmpty || selection.contains($0) }
        let other: FavPanelSide = panel == .left ? .right : .left
        let target = state.url(for: other)
        let local = target.isFileURL && !state.isRemotePanel(other) && !state.archiveState(for: other).isInsideArchive
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Shelf", systemImage: "tray.full").font(.title2)
                Spacer()
                Button("Done") { shelf.presented = nil }.keyboardShortcut(.cancelAction)
            }
            List(shelf.urls, id: \.self, selection: $selection) { url in
                HStack {
                    Text(url.lastPathComponent).frame(width: 220, alignment: .leading)
                    Text(url.deletingLastPathComponent().path).foregroundStyle(.secondary).truncationMode(.middle)
                }.lineLimit(1).tag(url)
            }
            Text("Destination: \(target.path)").lineLimit(1).truncationMode(.middle)
            ScrollView(.horizontal) {
                HStack {
                    Button("Copy (\(items.count))") { shelf.transfer(items, to: target, move: false, panel: panel, state: state) }
                        .keyboardShortcut("\u{F708}", modifiers: []).disabled(!local || state.focusedPanel != panel)
                    Button("Move (\(items.count))") { shelf.transfer(items, to: target, move: true, panel: panel, state: state) }
                        .keyboardShortcut("\u{F709}", modifiers: []).disabled(!local || state.focusedPanel != panel)
                    ShareLink(items: items)
                    Button("Pack…") {
                        shelf.presented = nil
                        CntMenuCoord.shared.presentCompressDialog(for: items.map { CustomFile(path: $0.path) }, panel: panel, appState: state)
                    }.disabled(!local || state.isRemotePanel(panel) || state.archiveState(for: panel).isInsideArchive)
                    Button("Multi-Rename…") {
                        shelf.presented = nil
                        MultiRenameCoordinator.shared.open(panel: panel, appState: state, selection: items.map { CustomFile(path: $0.path) }, selectionOnly: true)
                    }.disabled(items.count < 2)
                    Spacer()
                    Button("Remove from Shelf") {
                        shelf.remove(selection)
                        selection = []
                    }.disabled(selection.isEmpty)
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
        .onChange(of: shelf.urls) { selection.formIntersection(shelf.urls) }
        .onTapGesture { state.focusedPanel = panel }
    }
}
