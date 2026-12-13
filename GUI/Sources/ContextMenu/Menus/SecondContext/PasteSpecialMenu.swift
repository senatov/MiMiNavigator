import FileModelKit
import SwiftUI

// MARK: - Panel Creation
@MainActor
enum PanelCreation {
    // MARK: - Prompt for a single path component
    static func target(in directory: URL, title: String, name: String, action: String) async -> URL? {
        guard let value = await ErrorAlertService.promptText(title: title, message: "Name in \(directory.path)",
            initialValue: name, placeholder: name, confirmButton: action) else { return nil }
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              value != ".", value != "..", !value.contains("/"), !value.contains("\0") else {
            ErrorAlertService.show(title: title, message: "Enter a single file or folder name.")
            return nil
        }
        return directory.appendingPathComponent(value)
    }
}

// MARK: - Paste Special Menu
struct PasteSpecialMenu: View {
    @Environment(AppState.self) private var state
    let panel: FavPanelSide
    let directory: URL

    var body: some View {
        let board = NSPasteboard.general
        let text = board.availableType(from: [.string]) != nil
        let image = board.availableType(from: [.png, .tiff]) != nil
        if directory.isFileURL && state.pathURL(for: panel) == directory && !state.isRemotePanel(panel)
            && !state.archiveState(for: panel).isInsideArchive && (text || image) {
            Menu(contextTitle: "Paste Special", systemImage: "clipboard.fill") {
                if text {
                    Button(contextTitle: "Plain Text File…", systemImage: "doc.plaintext") { paste(name: "Clipboard.txt") }
                    Button(contextTitle: "Markdown File…", systemImage: "text.alignleft") { paste(name: "Clipboard.md") }
                }
                if image {
                    Button(contextTitle: "PNG Image…", systemImage: "photo") { paste(name: "Clipboard.png", image: .png) }
                    Button(contextTitle: "JPEG Image…", systemImage: "photo.fill") { paste(name: "Clipboard.jpg", image: .jpeg) }
                }
            }
        }
    }

    // MARK: - Capture clipboard before prompting
    private func paste(name: String, image: NSBitmapImageRep.FileType? = nil) {
        let board = NSPasteboard.general
        let data: Data?
        if let image {
            let bytes = board.data(forType: .png) ?? board.data(forType: .tiff)
            let bitmap = bytes.flatMap { NSBitmapImageRep(data: $0) }
            data = bitmap?.representation(using: image, properties: [:])
        } else {
            data = board.string(forType: .string)?.data(using: .utf8)
        }
        guard let data else {
            ErrorAlertService.show(title: "Paste Special", message: "Clipboard content is unavailable.")
            return
        }
        Task {
            guard let url = await PanelCreation.target(in: directory, title: "Paste Special", name: name, action: "Save") else { return }
            do {
                try await Task.detached { try data.write(to: url, options: .withoutOverwriting) }.value
                await state.scanner.clearCooldown(for: panel)
                await state.refreshFiles(for: panel, force: true)
            } catch {
                ErrorAlertService.show(title: "Cannot Save File", message: error.localizedDescription)
            }
        }
    }
}
