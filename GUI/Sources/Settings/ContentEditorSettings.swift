import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Content Editor
nonisolated struct ContentEditor: Codable, Identifiable, Sendable {
    let id: String
    let url: URL
    var useCopy: Bool
    var options = ""
    var name: String { url.deletingPathExtension().lastPathComponent }
    var arguments: [String] {
        options.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

// MARK: - Editor Preferences
nonisolated struct FavoriteEditor: Codable, Identifiable {
    // MARK: - Mode
    struct Mode: Codable {
        var enabled = false
        var useCopy = false
        var options = ""
    }
    let id: String
    let url: URL
    var text = Mode()
    var hex = Mode()
    var name: String { url.deletingPathExtension().lastPathComponent }

    // MARK: - Menu Entry
    func entry(for format: FileContentPage.Format) -> ContentEditor? {
        let mode = format == .text ? text : hex
        guard mode.enabled else { return nil }
        return ContentEditor(id: id, url: url, useCopy: mode.useCopy, options: mode.options)
    }

    // MARK: - Merge Previous Lists
    static func merge(_ lists: [String: [ContentEditor]]) -> [Self] {
        var result = [Self]()
        for format in [FileContentPage.Format.text, .hex] {
            for item in lists[format.rawValue] ?? [] {
                let mode = Mode(enabled: true, useCopy: item.useCopy, options: item.options)
                let index = result.firstIndex { $0.id == item.id } ?? result.count
                if index == result.count { result.append(Self(id: item.id, url: item.url)) }
                if format == .text { result[index].text = mode } else { result[index].hex = mode }
            }
        }
        return result
    }
}

// MARK: - Favorite Editors
@MainActor
@Observable
final class ContentEditors {
    static let shared = ContentEditors()
    private let key = "openWith.contentEditors.v2"
    var favorites: [FavoriteEditor] = [] {
        didSet {
            if let data = try? JSONEncoder().encode(favorites) { UserDefaults.standard.set(data, forKey: key) }
        }
    }

    // MARK: - Restore
    private init() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: key) {
            favorites = (try? JSONDecoder().decode([FavoriteEditor].self, from: data)) ?? []
        } else if let data = defaults.data(forKey: "openWith.contentEditors.v1"),
                  let saved = try? JSONDecoder().decode([String: [ContentEditor]].self, from: data) {
            favorites = FavoriteEditor.merge(saved)
        }
    }

    // MARK: - Add Applications
    func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = true
        panel.prompt = "Add Editors"
        panel.begin { response in
            guard response == .OK else { return }
            for url in panel.urls {
                guard let id = Bundle(url: url)?.bundleIdentifier,
                      !self.favorites.contains(where: { $0.id == id }) else { continue }
                var editor = FavoriteEditor(id: id, url: url)
                let binary = editor.name == "Hex Fiend"
                editor.text.enabled = !binary
                editor.hex.enabled = binary
                self.favorites.append(editor)
            }
        }
    }
}

// MARK: - Editor Settings
struct ContentEditorSettings: View {
    @State private var store = ContentEditors.shared

    // MARK: - Body
    var body: some View {
        SettingsGroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Open With editors", systemImage: "square.and.pencil").font(.headline)
                    Spacer()
                    Button("Add Editors…") { store.choose() }
                }
                Text("Choose where each editor appears. Editors open the original by default. Expand a row to configure copies and launch options.")
                    .font(.callout).foregroundStyle(.secondary)
                ForEach($store.favorites) { $editor in
                    Divider()
                    let id = editor.id
                    FavoriteEditorRow(editor: $editor) {
                        store.favorites.removeAll { $0.id == id }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Favorite Editor Row
private struct FavoriteEditorRow: View {
    @Binding var editor: FavoriteEditor
    let remove: () -> Void
    @State private var expanded = false

    // MARK: - Body
    var body: some View {
        HStack {
            Button {
                expanded.toggle()
            } label: {
                Label(editor.name, systemImage: expanded ? "chevron.down" : "chevron.right").lineLimit(1)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Options for \(editor.name)")
            .help(editor.url.path)
            Spacer()
            Toggle("Text", isOn: $editor.text.enabled).accessibilityLabel("\(editor.name) Text")
            Toggle("Hex", isOn: $editor.hex.enabled).accessibilityLabel("\(editor.name) Hex")
            Button("Remove \(editor.name)", systemImage: "trash", action: remove)
                .labelStyle(.iconOnly).buttonStyle(.borderless)
        }
        .toggleStyle(.checkbox)
        if expanded {
            EditorModeOptions(title: "Text", mode: $editor.text)
            EditorModeOptions(title: "Hex", mode: $editor.hex)
            Text("Temporary copies never update the source. For originals, separate launch arguments with |. The editor must support the requested mode.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Mode Options
private struct EditorModeOptions: View {
    let title: String
    @Binding var mode: FavoriteEditor.Mode

    // MARK: - Body
    var body: some View {
        HStack {
            Text(title).frame(width: 40, alignment: .leading)
            Toggle("Temporary copy", isOn: $mode.useCopy)
                .toggleStyle(.checkbox).accessibilityLabel("\(title) temporary copy")
            if !mode.useCopy {
                TextField("Launch options", text: $mode.options)
                    .textFieldStyle(.roundedBorder).accessibilityLabel("\(title) launch options")
            }
        }
        .disabled(!mode.enabled)
    }
}
