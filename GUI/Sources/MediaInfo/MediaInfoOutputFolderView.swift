import SwiftUI

// MARK: - Media conversion output folder
struct MediaInfoOutputFolderView: View {
    let directory: URL?
    let usesSourceDirectory: Bool
    let onUseSourceDirectory: () -> Void
    let onChooseDirectory: () -> Void

    // MARK: - Body
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Menu {
                Button(action: onUseSourceDirectory) {
                    if usesSourceDirectory {
                        Label("Same as Source", systemImage: "checkmark")
                    } else {
                        Text("Same as Source")
                    }
                }
                Button("Choose Folder…", systemImage: "folder", action: onChooseDirectory)
            } label: {
                Label(usesSourceDirectory ? "Same as Source" : "Custom Folder", systemImage: "folder")
            }
            .accessibilityLabel("Output folder")
            .accessibilityValue(usesSourceDirectory ? "Same as Source" : "Custom Folder")
            if let path = directory?.path {
                Text(path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(path)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
