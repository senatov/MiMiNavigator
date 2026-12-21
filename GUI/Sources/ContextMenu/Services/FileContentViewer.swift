import AppKit
import SwiftUI

extension OpenWithService {
    // MARK: - Inspect Without Launching
    func inspectContents(_ url: URL, as format: FileContentPage.Format) {
        Task {
            do {
                let local = isRemoteFileURL(url) ? try await remoteConnectionManager.downloadFile(remotePath: url.path) : url
                FileContentWindow.present(local, format: format)
            } catch {
                InAppNoticeCenter.shared.showError(title: "Download Failed", message: error.localizedDescription)
            }
        }
    }
}

// MARK: - Content Window
@MainActor
private final class FileContentWindow: NSWindowController, NSWindowDelegate {
    private static var controllers = Set<FileContentWindow>()

    // MARK: - Present
    static func present(_ url: URL, format: FileContentPage.Format) {
        let view = FileContentViewer(url: url, format: format)
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        let controller = FileContentWindow(window: window)
        controllers.insert(controller)
        window.delegate = controller
        window.title = "\(url.lastPathComponent) — \(format.rawValue)"
        window.setContentSize(NSSize(width: 820, height: 560))
        window.center()
        controller.showWindow(nil)
    }

    // MARK: - Release on Close
    func windowWillClose(_ notification: Notification) {
        Self.controllers.remove(self)
    }
}

// MARK: - Read-only Content Viewer
private struct FileContentViewer: View {
    let url: URL
    let format: FileContentPage.Format
    @State private var offset: UInt64 = 0
    @State private var page: FileContentPage?
    @State private var failure: String?
    private let step = UInt64(FileContentPage.pageSize)

    // MARK: - Body
    var body: some View {
        VStack {
            HStack {
                Button("Previous") { offset -= step }.disabled(offset == 0)
                Button("Next") { offset += step }.disabled(offset + step >= (page?.size ?? 0))
                Spacer()
                if let page {
                    Text("Offset \(offset) · \(page.size) bytes").monospacedDigit()
                }
            }
            if let failure {
                ContentUnavailableView(failure, systemImage: "exclamationmark.triangle")
            } else if let page {
                ScrollView(format == .hex ? [.horizontal, .vertical] : .vertical) {
                    Text(verbatim: page.size == 0 ? "Empty file" : page.content)
                        .font(.system(size: 13, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .id(offset)
            } else {
                ProgressView()
            }
        }
        .padding()
        .frame(minWidth: 480, maxWidth: .infinity, minHeight: 300, maxHeight: .infinity, alignment: .top)
        .task(id: offset) { await load(offset) }
    }

    // MARK: - Load Page
    private func load(_ position: UInt64) async {
        page = nil
        failure = nil
        do {
            let result = try await Task.detached { [url, format] in
                try FileContentPage(url: url, offset: position, format: format)
            }.value
            if !Task.isCancelled { page = result }
        } catch {
            if !Task.isCancelled { failure = error.localizedDescription }
        }
    }
}
