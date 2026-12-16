import SwiftUI
import FileModelKit

// MARK: - LocalCommands
struct LocalCommands: View {
    @Environment(AppState.self) private var state
    let files: [CustomFile]
    let panel: FavPanelSide
    let directory: URL
    var body: some View {
        let urls = files.map(\.urlValue)
        let first = files[0]
        if files.count == 1 && first.isDirectory {
            Button(contextTitle: "Open in Background Tab", systemImage: "plus.square.on.square") {
                _ = state.tabManager(for: panel).addTab(url: first.urlValue.resolvingSymlinksInPath(), activate: false)
            }.disabled(!state.tabManager(for: panel).canAddTab)
        }
        ForEach([false, true], id: \.self) { move in
            TransferMenu(files: files, panel: panel, directory: directory, move: move)
        }
        Menu(contextTitle: "Shelf (\(FileShelf.shared.urls.count))", systemImage: "tray.full") {
            Button("Add to Shelf") { FileShelf.shared.add(urls) }
            ShelfActions(panel: panel, directory: directory)
        }
        TagCommands(files: files, panel: panel)
        ArchiveCommands(files: files, panel: panel, directory: directory)
        Menu(contextTitle: "Tools", systemImage: "wrench.and.screwdriver") {
            Button(files.count > 1 ? "Programs Using Selection…" : first.isDirectory ? "Programs Using This Folder…" : "Programs Using This File…") { Task { await FileTools.programs(urls) } }
            if files.count == 1 && first.isDirectory {
                FolderAnalysis(directory: first.urlValue)
            }
        }
    }
}

// MARK: - TransferMenu
struct TransferMenu: View {
    @Environment(AppState.self) private var state
    let files: [CustomFile]
    let panel: FavPanelSide
    let directory: URL
    let move: Bool
    var body: some View {
        Menu(contextTitle: move ? "Move To" : "Copy To", systemImage: move ? "folder.badge.arrow.forward" : "doc.on.doc") {
            Button("Choose Folder…") {
                if let folder = FileTools.choose(directory) { transfer(folder) }
            }
            Button("New Folder…") {
                Task {
                    guard let folder = await PanelCreation.target(in: directory, title: "New Folder", name: "New Folder", action: "Create") else { return }
                    do {
                        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
                        transfer(folder)
                    } catch { NSApp.presentError(error) }
                }
            }
            let recent = UserDefaults.standard.stringArray(forKey: "transfer.recent") ?? []
            if !recent.isEmpty {
                Menu("Recent") {
                    ForEach(recent, id: \.self) { path in
                        Button(path) { transfer(URL(fileURLWithPath: path)) }
                    }
                }
            }
            Divider()
            let excluded = Set(files.map(\.id))
            let targets = state.displayedFiles(for: panel).lazy.filter { $0.isDirectory && !$0.isParentEntry && !excluded.contains($0.id) }.prefix(20)
            ForEach(Array(targets), id: \.id) { folder in
                Button(contextTitle: folder.nameStr, systemImage: "folder") { transfer(folder.urlValue) }
            }
        }
    }

    // MARK: - Transfer
    private func transfer(_ destination: URL) {
        guard FileTools.valid(files.map(\.urlValue), destination) else { return }
        let defaults = UserDefaults.standard
        let paths = defaults.stringArray(forKey: "transfer.recent") ?? []
        defaults.set(Array(([destination.path] + paths.filter { $0 != destination.path }).prefix(5)), forKey: "transfer.recent")
        if move {
            BatchOpsCoord.shared.executeMove(files: files, destination: destination, sourcePanel: panel, appState: state)
        } else {
            BatchOpsCoord.shared.executeCopy(files: files, destination: destination, sourcePanel: panel, appState: state)
        }
    }
}

// MARK: - FolderTools
struct FolderTools: View {
    @Environment(AppState.self) private var state
    let panel: FavPanelSide
    let directory: URL
    var body: some View {
        if directory.isFileURL && !state.isRemotePanel(panel) && !state.archiveState(for: panel).isInsideArchive {
            if !FileShelf.shared.urls.isEmpty {
                Menu(contextTitle: "Shelf (\(FileShelf.shared.urls.count))", systemImage: "tray.full") {
                    ShelfActions(panel: panel, directory: directory)
                }
            }
            HistoryCommands()
            FolderAnalysis(directory: directory)
        }
    }
}

// MARK: - QuickFileActions
struct QuickFileActions: View {
    @Environment(AppState.self) private var state
    let files: [CustomFile]
    let panel: FavPanelSide
    var body: some View {
        ControlGroup {
            Button("Cut", systemImage: "scissors") { ClipboardManager.shared.cut(files: files, from: panel) }
            Button("Copy", systemImage: "doc.on.doc") { ClipboardManager.shared.copy(files: files, from: panel) }
            Button("Paste", systemImage: "doc.on.clipboard") {
                Task { await CntMenuCoord.shared.performPaste(to: panel, appState: state) }
            }
            .disabled(!ClipboardManager.shared.hasContent)
            Button("Rename", systemImage: "pencil") {
                if files.count == 1 {
                    CntMenuCoord.shared.beginInlineRename(file: files[0], panel: panel, appState: state)
                } else {
                    MultiRenameCoordinator.shared.open(panel: panel, appState: state, selection: files)
                }
            }
            Button("Share", systemImage: "square.and.arrow.up") { CntMenuCoord.shared.share(files) }
            Button("Get Info", systemImage: "info.circle") {
                CntMenuCoord.shared.handleMultiSelectionAction(.getInfo, panel: panel, appState: state, selection: files)
            }
            Button("Move to Trash", systemImage: "trash") {
                CntMenuCoord.shared.requestDelete(files: files, sourcePanel: panel, appState: state)
            }
        }.controlGroupStyle(.compactMenu)
    }
}
