import SwiftUI
import FileModelKit

// MARK: - LocalCommands
struct LocalCommands: View {
    @Environment(AppState.self) private var state
    let files: [CustomFile]
    let panel: FavPanelSide
    var body: some View {
        let folder = files.count == 1 && (files[0].isDirectory || files[0].isSymbolicDirectory)
        Menu(contextTitle: "Tools", systemImage: "wrench.and.screwdriver") {
            TagCommands(files: files, panel: panel)
            ProgramsCommand(urls: files.map(\.urlValue), title: files.count > 1 ? "Programs Using Selection…" :
                folder ? "Programs Using This Folder…" : "Programs Using This File…")
            if folder { FolderAnalysis(directory: files[0].urlValue) }
            if files.contains(where: PhotoMetadataUpdate.supports) {
                Button(contextTitle: "Apply Photo Metadata", systemImage: "calendar.badge.clock") {
                    PhotoMetadataUpdate.shared.apply(to: files, on: panel, appState: state)
                }
                .disabled(PhotoMetadataUpdate.shared.isRunning)
            }
        }
    }
}

// MARK: - TransferMenu
struct TransferMenu: View {
    @Environment(AppState.self) private var state
    let files: [CustomFile]
    let panel: FavPanelSide
    let location: MenuLocation
    let folders: [URL]
    private var directory: URL { location.source }
    let move: Bool
    var body: some View {
        Menu(contextTitle: move ? "Move To" : "Copy To", systemImage: move ? "arrowshape.turn.up.right" : "doc.on.doc") {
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
            if recent.count == 1, let path = recent.first {
                Button(path) { transfer(URL(fileURLWithPath: path)) }
            } else if !recent.isEmpty {
                Menu("Recent") {
                    ForEach(recent, id: \.self) { path in
                        Button(path) { transfer(URL(fileURLWithPath: path)) }
                    }
                }
            }
            if !folders.isEmpty { Divider() }
            ForEach(folders, id: \.self) { folder in
                Button(contextTitle: folder.lastPathComponent, systemImage: "folder") { transfer(folder) }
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
            Menu(contextTitle: "Folder Tools", systemImage: "wrench.and.screwdriver") {
                FolderAnalysis(directory: directory)
            }
        }
    }
}

// MARK: - Paste in the current panel without the quick action bar
struct PanelPasteCommand: View {
    @Environment(AppState.self) private var state
    let panel: FavPanelSide

    var body: some View {
        Button(contextTitle: PanelBackgroundAction.paste.title, systemImage: PanelBackgroundAction.paste.systemImage) {
            Task { await CntMenuCoord.shared.performPaste(to: panel, appState: state) }
        }
        .disabled(!ClipboardManager.shared.hasContent)
    }
}

// MARK: - QuickFileActions
struct QuickFileActions: View {
    @Environment(AppState.self) private var state
    let files: [CustomFile]
    let panel: FavPanelSide
    var body: some View {
        ControlGroup {
            Button(quick: "Cut", systemImage: "scissors") { ClipboardManager.shared.cut(files: files, from: panel) }
                .help("Cut (⌘X)")
            Button(quick: "Copy", systemImage: "doc.on.doc") { ClipboardManager.shared.copy(files: files, from: panel) }
                .help("Copy (⌘C)")
            Button(quick: "Paste", systemImage: "clipboard") {
                Task { await CntMenuCoord.shared.performPaste(to: panel, appState: state) }
            }
            .help("Paste (⌘V)")
            .disabled(!ClipboardManager.shared.hasContent)
            Button(quick: files.count == 1 ? "Rename" : "Multi-Rename…", systemImage: "pencil") {
                if files.count == 1 {
                    CntMenuCoord.shared.beginInlineRename(file: files[0], panel: panel, appState: state)
                } else {
                    MultiRenameCoordinator.shared.open(panel: panel, appState: state, selection: files)
                }
            }
            .help(files.count == 1 ? "Rename (F2)" : "Multi-Rename…")
            Button(quick: "Share", systemImage: "square.and.arrow.up") { CntMenuCoord.shared.share(files) }
                .help("Share")
            Button(quick: "Move to Trash", systemImage: "trash") {
                CntMenuCoord.shared.requestDelete(files: files, sourcePanel: panel, appState: state)
            }
            .help("Move to Trash (⌘⌫)")
            if files.count == 1, let file = files.first {
                Button(quick: "Get Info", systemImage: "info.circle") {
                    FinderIntegration.showGetInfo(for: file.urlValue)
                }
                .help("Get Info")
            }
        }
        .controlGroupStyle(.palette)
    }
}

// MARK: - Quick action label
extension Button where Label == SwiftUI.Label<Text, Image> {
    @MainActor
    init(quick title: String, systemImage: String, action: @escaping @MainActor () -> Void) {
        self.init(action: action) {
            SwiftUI.Label {
                Text(title)
            } icon: {
                Image(nsImage: ContextMenuIcon.image(systemImage, quick: true)).renderingMode(.original)
            }
        }
    }
}
