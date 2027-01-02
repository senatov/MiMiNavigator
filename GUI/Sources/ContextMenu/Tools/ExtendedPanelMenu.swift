import AppKit
import FileModelKit
import SwiftUI

// MARK: - Option-click tools for local panel items
struct ExtendedPanelMenu: View {
    let files: [CustomFile]
    let panel: FavPanelSide
    let opposite: URL?

    // MARK: - Freeze comparison targets before menu tracking begins
    init(files: [CustomFile], panel: FavPanelSide, state: AppState) {
        self.files = files
        self.panel = panel
        let other: FavPanelSide = panel == .left ? .right : .left
        if files.count == 1, !state.isRemotePanel(other), !state.archiveState(for: other).isInsideArchive,
           let item = state.panel(other).selectedFile, !item.isParentEntry, item.urlValue.isFileURL,
           item.isDirectory == files[0].isDirectory, item.urlValue != files[0].urlValue {
            opposite = item.urlValue
        } else {
            opposite = nil
        }
    }

    var body: some View {
        let urls = files.map(\.urlValue)
        let single = files.count == 1
        let regular = files.allSatisfy { !$0.isDirectory && !$0.isSymbolicDirectory }
        if regular {
            Button(contextTitle: "Calculate Checksum (SHA-256)", systemImage: "number.square") {
                Task { await Self.checksums(urls) }
            }
        }
        if single {
            Button(contextTitle: "Compare with Other Panel", systemImage: "rectangle.split.2x1") {
                guard let opposite else { return }
                let current = urls[0].path
                DiffToolLauncher.launch(left: panel == .left ? current : opposite.path, right: panel == .right ? current : opposite.path)
            }
            .disabled(opposite == nil)
        } else if files.count == 2 && files[0].isDirectory == files[1].isDirectory {
            Button(contextTitle: "Compare Selected Items", systemImage: "rectangle.split.2x1") {
                DiffToolLauncher.launch(left: urls[0].path, right: urls[1].path)
            }
        }
        if ArchiveInspection.supports(files) { ArchiveInspection(files: files) }
        if single && regular { ContentEditorMenu(url: urls[0], format: .hex) }
        if single && (files[0].isSymbolicLink || files[0].isAlias) {
            Button(contextTitle: "Reveal Link Target", systemImage: "arrow.turn.up.right") {
                Self.revealTarget(urls[0], alias: files[0].isAlias)
            }
        }
        Button(contextTitle: "Copy Shell-Quoted Path", systemImage: "terminal") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(urls.map(Self.quotedPath).joined(separator: " "), forType: .string)
        }
        Divider()
        Button(contextTitle: "Show Extended Attributes", systemImage: "list.bullet.rectangle") {
            Task {
                let report = await Task.detached(priority: .utility) {
                    urls.map(Self.attributes).joined(separator: "\n\n")
                }.value
                _ = FileTools.report("Extended Attributes", report)
            }
        }
        ProgramsCommand(urls: urls, title: single ? "Programs Using This Item…" : "Programs Using Selection…")
    }

    // MARK: - Quote each path as a single shell argument
    nonisolated static func quotedPath(_ url: URL) -> String {
        "'" + url.path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    // MARK: - Compute without trusting cached metadata
    private static func checksums(_ urls: [URL]) async {
        var lines: [String] = []
        for url in urls {
            let hash = await FileContentHashCache.shared.checksum(for: url)
            lines.append("\(hash ?? "Unreadable or changed")  \(url.path)")
        }
        _ = FileTools.report("SHA-256", lines.joined(separator: "\n"))
    }

    // MARK: - Reveal the resolved target without opening its contents
    private static func revealTarget(_ url: URL, alias: Bool) {
        do {
            let target = try alias ? URL(resolvingAliasFileAt: url, options: [.withoutUI]) : url.resolvingSymlinksInPath()
            guard target != url, FileManager.default.fileExists(atPath: target.path) else { throw CocoaError(.fileNoSuchFile) }
            NSWorkspace.shared.activateFileViewerSelecting([target])
        } catch { NSApp.presentError(error) }
    }

    // MARK: - Show attribute names and lengths without loading binary resource forks
    nonisolated static func attributes(_ url: URL) -> String {
        let length = listxattr(url.path, nil, 0, XATTR_NOFOLLOW)
        guard length > 0 else { return url.path + "\n" + (length == 0 ? "No extended attributes" : String(cString: strerror(errno))) }
        var names = [CChar](repeating: 0, count: length)
        let count = listxattr(url.path, &names, length, XATTR_NOFOLLOW)
        guard count >= 0 else { return "\(url.path)\n\(String(cString: strerror(errno)))" }
        let rows = names.prefix(count).split(separator: 0).map { part in
            let name = String(decoding: part.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            let size = getxattr(url.path, name, nil, 0, 0, XATTR_NOFOLLOW)
            return name + (size >= 0 ? "  \(size) bytes" : "  unavailable")
        }
        return ([url.path] + rows.sorted()).joined(separator: "\n")
    }
}
