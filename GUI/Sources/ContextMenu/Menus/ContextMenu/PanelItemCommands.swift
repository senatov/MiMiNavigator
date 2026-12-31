import FileModelKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Panel Item Commands
struct PanelItemCommands: View {
    @Environment(AppState.self) private var state
    let files: [CustomFile]
    let clicked: CustomFile
    let panel: FavPanelSide
    let location: MenuLocation
    let folders: [URL]
    var compact = false
    /// Single local items get Copy To, Move To and Shelf from ItemOperationsMenu.
    var includesTransferCommands = true
    private var other: FavPanelSide { panel == .left ? .right : .left }

    var body: some View {
        let source = location.source
        let local = location.local
        if !local, let destination = location.destination, !location.inArchive, source.standardized != destination.standardized {
            let direction = panel == .left ? "→" : "←"
            let folder = destination.lastPathComponent.isEmpty ? "/" : destination.lastPathComponent
            let suffix = "to \(direction) \(folder)"
            Button(contextTitle: "Copy \(suffix)", systemImage: "doc.on.doc") {
                guard state.url(for: panel) == source, state.pathURL(for: other) == destination else { return }
                BatchOpsCoord.shared.initiateCopy(files: files, sourcePanel: panel, appState: state)
            }
            if source.scheme != "s3" && destination.scheme != "s3" {
                Button(contextTitle: "Move \(suffix)", systemImage: panel == .left ? "arrowshape.turn.up.right.fill" : "arrowshape.turn.up.left.fill") {
                    guard state.url(for: panel) == source, state.pathURL(for: other) == destination else { return }
                    BatchOpsCoord.shared.initiateMove(files: files, sourcePanel: panel, appState: state)
                }
            }
        }
        if files.count == 1 && !compact {
            Button(contextTitle: "Rename…", systemImage: "pencil") {
                CntMenuCoord.shared.beginInlineRename(file: clicked, panel: panel, appState: state)
            }
        } else if files.count > 1 && local && files.allSatisfy({ $0.urlValue.isFileURL && !$0.isParentEntry }) {
            if !compact {
                Button(contextTitle: "Multi-Rename…", systemImage: "text.line.first.and.arrowtriangle.forward") {
                    MultiRenameCoordinator.shared.open(panel: panel, appState: state, selection: files)
                }
            }
            let sourcePath = source.path
            let normalizedSource = source.standardizedFileURL.path
            if files.allSatisfy({ file in
                let parent = file.urlValue.deletingLastPathComponent()
                return parent.path == sourcePath || parent.standardizedFileURL.path == normalizedSource
            }) {
                Button(contextTitle: "New Folder with Selection…", systemImage: "folder.badge.plus") {
                    Task { await groupSelection(in: source) }
                }
            }
        }
        if local && !files.isEmpty && files.allSatisfy({ !$0.isParentEntry && $0.urlValue.isFileURL }) {
            LocalCommands(files: files, panel: panel, location: location, folders: folders,
                          includesTransferCommands: includesTransferCommands)
        }
        Menu(contextTitle: "Copy Name or Path", systemImage: "doc.on.clipboard") {
            Button(contextTitle: "Name", systemImage: "textformat") { copy { $0.lastPathComponent } }
            Button(contextTitle: "Name Without Extension", systemImage: "textformat.abc") { copy { $0.deletingPathExtension().lastPathComponent } }
            Button(contextTitle: "Full Path", systemImage: "point.topleft.down.to.point.bottomright.curvepath") { copy { $0.path } }
            Button(contextTitle: "Parent Folder Path", systemImage: "folder") { copy { $0.deletingLastPathComponent().path } }
            if local {
                Button(contextTitle: "Shell-Quoted Path", systemImage: "terminal") { copy(separator: " ") { "'" + $0.path.replacingOccurrences(of: "'", with: "'\\''") + "'" } }
                Button(contextTitle: "File URL", systemImage: "link") { copy { $0.absoluteString } }
                Button(contextTitle: "Markdown Link", systemImage: "link.badge.plus") { copy { "[\($0.lastPathComponent)](<\($0.absoluteString)>)" } }
            }
            if files.count > 1 {
                Button(contextTitle: "Paths as JSON", systemImage: "curlybraces") {
                    let paths = files.map { $0.urlValue.path }
                    if let data = try? JSONEncoder().encode(paths) { write(String(decoding: data, as: UTF8.self)) }
                }
            }
        }
        Menu(contextTitle: "Selection", systemImage: "checklist") {
            let ext = clicked.urlValue.pathExtension
            if !clicked.isDirectory && !ext.isEmpty {
                Button(contextTitle: "Select All *.\(ext)", systemImage: "checkmark.square") {
                    select { !$0.isDirectory && $0.urlValue.pathExtension.caseInsensitiveCompare(ext) == .orderedSame }
                }
            }
            if !clicked.isDirectory, let type = UTType(filenameExtension: ext),
               let family = [UTType.image, .movie, .audio, .text, .archive].first(where: { type.conforms(to: $0) }) {
                Button(contextTitle: "Select All of Type: \(family.localizedDescription ?? family.identifier)", systemImage: "square.stack.3d.up") {
                    select { !$0.isDirectory && UTType(filenameExtension: $0.urlValue.pathExtension)?.conforms(to: family) == true }
                }
            }
            Button(contextTitle: "Select by Mask…", systemImage: "text.magnifyingglass") {
                state.focusedPanel = panel
                state.markByPattern()
            }
            Button(contextTitle: "Select Names Not Visible in Other Panel", systemImage: "rectangle.split.2x1") {
                let names = Set(state.displayedFiles(for: other).map(\.nameStr))
                select { !names.contains($0.nameStr) }
            }
            Divider()
            Button(contextTitle: "Invert Selection", systemImage: "arrow.triangle.2.circlepath") {
                let marked = state.markedFiles(for: panel)
                select { !marked.contains($0.id) }
            }
            Button(contextTitle: "Clear Selection", systemImage: "minus.square") { state.unmarkAll(on: panel) }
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
