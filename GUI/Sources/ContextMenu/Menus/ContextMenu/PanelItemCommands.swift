import FileModelKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Panel Item Commands
struct PanelItemCommands: View {
    @Environment(AppState.self) private var state
    let files: [CustomFile]
    let clicked: CustomFile
    let panel: FavPanelSide
    private var other: FavPanelSide { panel == .left ? .right : .left }

    var body: some View {
        let source = state.url(for: panel)
        let local = source.isFileURL && !state.isRemotePanel(panel) && !state.archiveState(for: panel).isInsideArchive
        if let destination = state.pathURL(for: other), !state.archiveState(for: other).isInsideArchive,
           !state.archiveState(for: panel).isInsideArchive, source.standardized != destination.standardized {
            let direction = panel == .left ? "→" : "←"
            let folder = destination.lastPathComponent.isEmpty ? "/" : destination.lastPathComponent
            let suffix = "to \(direction) \(folder)"
            Button("Copy \(suffix)", systemImage: "doc.on.doc") {
                guard state.url(for: panel) == source, state.pathURL(for: other) == destination else { return }
                BatchOpsCoord.shared.initiateCopy(files: files, sourcePanel: panel, appState: state)
            }
            if source.scheme != "s3" && destination.scheme != "s3" {
                Button("Move \(suffix)", systemImage: "folder") {
                    guard state.url(for: panel) == source, state.pathURL(for: other) == destination else { return }
                    BatchOpsCoord.shared.initiateMove(files: files, sourcePanel: panel, appState: state)
                }
            }
        }
        if files.count == 1 {
            Button("Rename…", systemImage: "pencil") {
                CntMenuCoord.shared.beginInlineRename(file: clicked, panel: panel, appState: state)
            }
        } else if local && files.allSatisfy({ $0.urlValue.isFileURL && !$0.isParentEntry }) {
            Button("Multi-Rename…", systemImage: "text.line.first.and.arrowtriangle.forward") {
                MultiRenameCoordinator.shared.open(panel: panel, appState: state, selection: files)
            }
            if files.allSatisfy({ $0.urlValue.deletingLastPathComponent().standardizedFileURL.path == source.standardizedFileURL.path }) {
                Button("New Folder with Selection…", systemImage: "folder.badge.plus") {
                    Task { await groupSelection(in: source) }
                }
            }
        }
        Menu("Copy As", systemImage: "doc.on.clipboard") {
            Button("Name") { copy { $0.lastPathComponent } }
            Button("Name Without Extension") { copy { $0.deletingPathExtension().lastPathComponent } }
            Button("Full Path") { copy { $0.path } }
            Button("Parent Folder Path") { copy { $0.deletingLastPathComponent().path } }
            if local {
                Button("Shell-Quoted Path") { copy(separator: " ") { "'" + $0.path.replacingOccurrences(of: "'", with: "'\\''") + "'" } }
                Button("File URL") { copy { $0.absoluteString } }
                Button("Markdown Link") { copy { "[\($0.lastPathComponent)](<\($0.absoluteString)>)" } }
            }
            if files.count > 1 {
                Button("Paths as JSON") {
                    let paths = files.map { $0.urlValue.path }
                    if let data = try? JSONEncoder().encode(paths) { write(String(decoding: data, as: UTF8.self)) }
                }
            }
        }
        Menu("Selection", systemImage: "checklist") {
            let ext = clicked.urlValue.pathExtension
            if !clicked.isDirectory && !ext.isEmpty {
                Button("Select All *.\(ext)") {
                    select { !$0.isDirectory && $0.urlValue.pathExtension.caseInsensitiveCompare(ext) == .orderedSame }
                }
            }
            if !clicked.isDirectory, let type = UTType(filenameExtension: ext),
               let family = [UTType.image, .movie, .audio, .text, .archive].first(where: { type.conforms(to: $0) }) {
                Button("Select All of Type: \(family.localizedDescription ?? family.identifier)") {
                    select { !$0.isDirectory && UTType(filenameExtension: $0.urlValue.pathExtension)?.conforms(to: family) == true }
                }
            }
            Button("Select by Mask…") {
                state.focusedPanel = panel
                state.markByPattern()
            }
            Button("Select Names Not Visible in Other Panel") {
                let names = Set(state.displayedFiles(for: other).map(\.nameStr))
                select { !names.contains($0.nameStr) }
            }
            Divider()
            Button("Invert Selection") {
                let marked = state.markedFiles(for: panel)
                select { !marked.contains($0.id) }
            }
            Button("Clear Selection") { state.unmarkAll(on: panel) }
        }
    }

    // MARK: - Select visible rows
    private func select(_ matches: (CustomFile) -> Bool) {
        let rows = state.displayedFiles(for: panel).filter { !$0.isParentEntry && matches($0) }
        state.focusedPanel = panel
        state.setMarkedFiles(Set(rows.map(\.id)), for: panel)
    }

    // MARK: - Format clipboard
    private func copy(separator: String = "\n", _ format: (URL) -> String) {
        write(files.map { format($0.urlValue) }.joined(separator: separator))
    }

    // MARK: - Write clipboard
    private func write(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    // MARK: - Group selection
    private func groupSelection(in directory: URL) async {
        guard let folder = await PanelCreation.target(in: directory, title: "New Folder with Selection", name: "New Folder", action: "Move \(files.count) Items"),
              state.url(for: panel) == directory else { return }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
            BatchOpsCoord.shared.executeMove(files: files, destination: folder, sourcePanel: panel, appState: state)
        } catch {
            ErrorAlertService.show(title: "Cannot Create Folder", message: error.localizedDescription)
        }
    }
}
