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

// MARK: - Favorite Editors
@MainActor
@Observable
final class ContentEditors {
    static let shared = ContentEditors()
    private let key = "openWith.contentEditors.v1"
    var lists: [String: [ContentEditor]] = [:] {
        didSet {
            if let data = try? JSONEncoder().encode(lists) { UserDefaults.standard.set(data, forKey: key) }
        }
    }

    // MARK: - Restore
    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([String: [ContentEditor]].self, from: data) {
            lists = saved
        }
    }

    // MARK: - Add Applications
    func choose(for format: FileContentPage.Format) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = true
        panel.prompt = "Add Editors"
        panel.begin { response in
            guard response == .OK else { return }
            for url in panel.urls {
                guard let id = Bundle(url: url)?.bundleIdentifier,
                      !self.lists[format.rawValue, default: []].contains(where: { $0.id == id }) else { continue }
                let copy = format == .hex && id.hasPrefix("dev.zed.")
                self.lists[format.rawValue, default: []].append(ContentEditor(id: id, url: url, useCopy: copy))
            }
        }
    }
}

// MARK: - Editor Preferences
struct ContentEditorSettings: View {
    @State private var format = FileContentPage.Format.text
    @State private var store = ContentEditors.shared

    // MARK: - Editors for Selected Mode
    private var editors: Binding<[ContentEditor]> {
        let key = format.rawValue
        return Binding(get: { store.lists[key] ?? [] }, set: { store.lists[key] = $0 })
    }

    // MARK: - Body
    var body: some View {
        SettingsGroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Open With editors", systemImage: "square.and.pencil").font(.headline)
                    Spacer()
                    Picker("View as", selection: $format) {
                        Text("Text").tag(FileContentPage.Format.text)
                        Text("Hex").tag(FileContentPage.Format.hex)
                    }
                    .pickerStyle(.segmented).frame(width: 170)
                    Button("Add Editors…") { store.choose(for: format) }
                }
                Text("Original lets the editor modify the file. The editor must support the selected mode. A temporary UTF-8 or hex copy never writes back to the original.")
                ForEach(editors) { $editor in
                    Divider()
                    HStack {
                        Text(editor.name).lineLimit(1).help(editor.url.path)
                        Spacer()
                        Picker("Open", selection: $editor.useCopy) {
                            Text("Original").tag(false)
                            Text("Temporary copy").tag(true)
                        }
                        .labelsHidden().frame(width: 145)
                        if !editor.useCopy {
                            TextField("Launch options", text: $editor.options)
                                .textFieldStyle(.roundedBorder).frame(width: 135)
                        }
                        Button("Remove \(editor.name)", systemImage: "trash") {
                            let id = editor.id
                            editors.wrappedValue.removeAll { $0.id == id }
                        }
                        .labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                }
                if store.lists[format.rawValue]?.isEmpty == false {
                    Text("Optional launch arguments for the app executable, separated by |. The file path is appended automatically. Leave blank for normal opening.").font(.caption)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
