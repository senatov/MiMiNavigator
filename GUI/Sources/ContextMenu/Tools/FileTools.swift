import SwiftUI
import FileModelKit

// MARK: - FileTools
@MainActor enum FileTools {
    // MARK: - Choose
    static func choose(_ directory: URL) -> URL? {
        let picker = NSOpenPanel()
        picker.directoryURL = directory
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        return picker.runModal() == .OK ? picker.url : nil
    }

    // MARK: - Validate
    static func valid(_ urls: [URL], _ destination: URL) -> Bool {
        let path = destination.resolvingSymlinksInPath().standardizedFileURL.path
        var folder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &folder), folder.boolValue,
              urls.allSatisfy({ url in
                  let source = url.resolvingSymlinksInPath().standardizedFileURL
                  return source.path != path && !path.hasPrefix(source.path + "/") && source.deletingLastPathComponent().path != path
              }) else {
            ErrorAlertService.show(title: "Invalid Destination", message: "Choose an existing folder outside the selection and different from its source folders.")
            return false
        }
        return true
    }

    // MARK: - Report
    static func report(_ title: String, _ details: String, action: String? = nil) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        let scroll = NSTextView.scrollableTextView()
        scroll.frame.size = NSSize(width: 520, height: 260)
        if let text = scroll.documentView as? NSTextView {
            text.isEditable = false
            text.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
            text.string = details
        }
        alert.accessoryView = scroll
        alert.addButton(withTitle: action ?? "Close")
        if action != nil { alert.addButton(withTitle: "Cancel") }
        return alert.runModal() == .alertFirstButtonReturn
    }

    // MARK: - Refresh
    static func refresh(_ state: AppState) async {
        for side in [FavPanelSide.left, .right] {
            await state.scanner.clearCooldown(for: side)
            await state.refreshFiles(for: side, force: true)
        }
    }
}

// MARK: - TagCommands
struct TagCommands: View {
    @Environment(AppState.self) private var state
    let files: [CustomFile]
    let panel: FavPanelSide
    var body: some View {
        let counts = files.flatMap(\.finderTags).reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 }
        let current = Set(counts.keys)
        let tags = current.union(NSWorkspace.shared.fileLabels.dropFirst().filter { !$0.isEmpty }).sorted()
        Menu(contextTitle: "Finder Tags", systemImage: "tag") {
            ForEach(tags, id: \.self) { tag in
                let count = counts[tag, default: 0]
                Button(contextTitle: tag, systemImage: count == 0 ? "tag" : count == files.count ? "checkmark" : "minus") {
                    update(tag, remove: count == files.count)
                }
            }
            Button("Add Tag…") {
                Task {
                    if let tag = await ErrorAlertService.promptText(title: "Add Finder Tag", message: "Tag name", initialValue: "", placeholder: "Work", confirmButton: "Add")?.trimmingCharacters(in: .whitespacesAndNewlines), !tag.isEmpty {
                        update(tag, remove: false)
                    }
                }
            }
            if !current.isEmpty {
                Button("Select Files with Same Tag") {
                    let matches = state.displayedFiles(for: panel).filter { !$0.isParentEntry && !current.isDisjoint(with: $0.finderTags) }
                    state.setMarkedFiles(Set(matches.map(\.id)), for: panel)
                }
                Button("Remove All Tags") { update(nil, remove: true) }
            }
        }
    }

    // MARK: - Update
    private func update(_ tag: String?, remove: Bool) {
        let urls = files.map(\.urlValue)
        Task {
            let failures = await Task.detached {
                urls.compactMap { url -> String? in
                    do {
                        var tags = try url.resourceValues(forKeys: [.tagNamesKey]).tagNames ?? []
                        if let tag {
                            tags.removeAll { $0 == tag }
                            if !remove { tags.append(tag) }
                        } else { tags = [] }
                        try (url as NSURL).setResourceValue(tags, forKey: .tagNamesKey)
                        return nil
                    } catch { return "\(url.path): \(error.localizedDescription)" }
                }
            }.value
            await FileTools.refresh(state)
            if !failures.isEmpty { _ = FileTools.report("Tag Update Failed", failures.joined(separator: "\n")) }
        }
    }
}

// MARK: - ProgramsCommand
struct ProgramsCommand: View {
    let urls: [URL]
    let title: String

    var body: some View {
        Button(contextTitle: title, systemImage: "wrench.and.screwdriver") {
            DispatchQueue.main.async { showReport() }
        }
    }

    // MARK: - Present after AppKit finishes tracking the menu
    private func showReport() {
        guard let parent = NSApp.windows.first(where: { $0.isVisible && $0.identifier?.rawValue.hasPrefix("main-AppWindow") == true }) ?? NSApp.mainWindow,
              parent.attachedSheet == nil else { return }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 472, height: 296), styleMask: [.titled], backing: .buffered, defer: false)
        window.title = String(title.dropLast())
        window.contentViewController = NSHostingController(rootView: OpenProgramsView(urls: urls) { [weak window] in
            if let window { window.sheetParent?.endSheet(window) }
        })
        log.debug("[FileOps] presenting open programs for \(urls.count) items")
        parent.beginSheet(window)
    }
}

// MARK: - OpenProgramsView
struct OpenProgramsView: View {
    let urls: [URL]
    let close: () -> Void
    @State private var details = ""
    @State private var loading = true
    @State private var revision = 0

    var body: some View {
        VStack(alignment: .leading) {
            Text(urls.count == 1 ? urls[0].path : "\(urls.count) selected items")
                .lineLimit(1).truncationMode(.middle).font(.headline)
            ScrollView {
                Text(details).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Button("Refresh") {
                    loading = true
                    revision += 1
                }.disabled(loading)
                if loading {
                    ProgressView().controlSize(.small)
                    Text("Checking open files…").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Close", action: close).keyboardShortcut(.cancelAction)
            }
        }
        .padding(16)
        .frame(width: 472, height: 296)
        .task(id: revision) {
            let selection = urls
            let lines = await Task.detached(priority: .userInitiated) {
                FileOperationDiagnostics.programs(selection)
            }.value
            guard !Task.isCancelled else { return }
            if let lines {
                details = lines.isEmpty ? "No visible open handles found." : lines.joined(separator: "\n")
            } else {
                details = "Could not read open files. The query failed or timed out."
            }
            log.debug("[FileOps] open programs finished: \(lines?.count ?? -1) processes")
            loading = false
        }
    }
}
