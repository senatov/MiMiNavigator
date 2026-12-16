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

    // MARK: - Programs
    static func programs(_ urls: [URL]) async {
        while true {
            let lines = await Task.detached {
                FileOperationDiagnostics.programs(urls)
            }.value
            let details = lines?.joined(separator: "\n") ?? "Could not read open files. The query failed or timed out."
            if !report("Programs Using Selection", details.isEmpty ? "No visible open handles found." : details, action: "Refresh") { return }
        }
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
