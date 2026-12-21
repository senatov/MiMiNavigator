import SwiftUI

// MARK: - Content Editor Menu
struct ContentEditorMenu: View {
    let url: URL
    let format: FileContentPage.Format

    // MARK: - Body
    var body: some View {
        let editors = ContentEditors.shared.lists[format.rawValue] ?? []
        let title = "View as " + format.rawValue
        let symbol = format == .hex ? "number.square" : "doc.plaintext"
        if editors.isEmpty {
            Button(contextTitle: title, systemImage: symbol) {
                OpenWithService.shared.inspectContents(url, as: format)
            }
        } else {
            Menu(contextTitle: title, systemImage: symbol) {
                Button("MiMiNavigator (Read Only)") {
                    OpenWithService.shared.inspectContents(url, as: format)
                }
                Divider()
                ForEach(editors) { editor in
                    Button(editor.name + (editor.useCopy ? " — Temporary Copy" : url.isFileURL ? " — Original" : " — Downloaded Copy")) {
                        OpenWithService.shared.openContent(url, format: format, editor: editor)
                    }
                }
            }
        }
    }
}
