import AppKit

extension OpenWithService {
    // MARK: - Open in Favorite Editor
    func openContent(_ url: URL, format: FileContentPage.Format, editor: ContentEditor) {
        guard let app = resolvedApplicationURL(bundleIdentifier: editor.id, fallbackURL: editor.url) else {
            InAppNoticeCenter.shared.showError(title: "Editor Not Found", message: editor.name)
            return
        }
        Task {
            do {
                let local = isRemoteFileURL(url) ? try await remoteConnectionManager.downloadFile(remotePath: url.path) : url
                if editor.useCopy {
                    guard confirmLargeCopy(local, format: format) else { return }
                    let copy = try await Task.detached {
                        try FileContentPage.temporaryCopy(of: local, format: format)
                    }.value
                    ExternalApplicationLauncher.shared.open(fileURL: copy, applicationURL: app, bundleIdentifier: editor.id)
                } else if editor.arguments.isEmpty {
                    ExternalApplicationLauncher.shared.open(fileURL: local, applicationURL: app, bundleIdentifier: editor.id)
                } else {
                    guard let executable = Bundle(url: app)?.executableURL else { throw CocoaError(.fileNoSuchFile) }
                    let process = Process()
                    process.executableURL = executable
                    process.arguments = editor.arguments + [local.path]
                    process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
                    process.terminationHandler = { process in
                        guard process.terminationStatus != 0 else { return }
                        Task { @MainActor in
                            InAppNoticeCenter.shared.showError(title: "Editor Exited", message: "\(editor.name) exited with status \(process.terminationStatus). Check launch options.")
                        }
                    }
                    try process.run()
                }
            } catch {
                InAppNoticeCenter.shared.showError(title: "Cannot Open in \(editor.name)", message: error.localizedDescription)
            }
        }
    }

    // MARK: - Large Copy Confirmation
    private func confirmLargeCopy(_ url: URL, format: FileContentPage.Format) -> Bool {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size >= 16 * 1024 * 1024 else { return true }
        let alert = NSAlert()
        alert.messageText = "Create a temporary copy of \(url.lastPathComponent)?"
        let displaySize = ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
        let detail = format == .hex ? "A hex dump takes about five times the original size." : "UTF-8 conversion may increase the size."
        alert.informativeText = "The original is \(displaySize). \(detail) The built-in viewer reads one page at a time."
        alert.addButton(withTitle: "Create Copy")
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }
}
