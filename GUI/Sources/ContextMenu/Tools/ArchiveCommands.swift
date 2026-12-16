import SwiftUI
import FileModelKit
import ArchiveKit

// MARK: - ExtractionMode
enum ExtractionMode: Sendable {
    case smart, here, separate
}

// MARK: - ArchiveCommands
struct ArchiveCommands: View {
    @Environment(AppState.self) private var state
    let files: [CustomFile]
    let panel: FavPanelSide
    let directory: URL
    var body: some View {
        let format = ArchiveFormat(rawValue: UserPreferences.shared.snapshot.archiveDefaultFormat) ?? .zip
        let archives = files.allSatisfy { !$0.isDirectory && ArchiveFormatDetector.detect(url: $0.urlValue) != nil }
        Menu(contextTitle: archives ? "Extract & Compress" : "Quick Compress", systemImage: "archivebox") {
            if archives {
                Button("Extract Smartly") { extract(.smart, directory) }
                Button("Extract Here") { extract(.here, directory) }
                Button(files.count == 1 ? "Extract to “\(Self.stem(files[0].urlValue))/”" : "Extract Each to Its Own Folder") { extract(.separate, directory) }
                let other: FavPanelSide = panel == .left ? .right : .left
                if !state.isRemotePanel(other), !state.archiveState(for: other).isInsideArchive, state.url(for: other).isFileURL {
                    Button("Extract to Other Panel") { extract(.smart, state.url(for: other)) }
                }
                Button("Extract to…") {
                    if let target = FileTools.choose(directory) { extract(.smart, target) }
                }
                Divider()
            }
            Button("Compress to \(format.fileExtension.uppercased())") {
                let name = files.count == 1 ? files[0].urlValue.deletingPathExtension().lastPathComponent : "Archive"
                let target = directory.appendingPathComponent(name + "." + format.fileExtension)
                guard !FileManager.default.fileExists(atPath: target.path) else {
                    ErrorAlertService.show(title: "Archive Already Exists", message: target.path)
                    return
                }
                Task { await CntMenuCoord.shared.performPack(files: files, archiveName: name, format: format, destination: directory, appState: state) }
            }
        }
    }

    // MARK: - Stem
    nonisolated static func stem(_ url: URL) -> String {
        let base = url.deletingPathExtension()
        let name = base.pathExtension.lowercased() == "tar" ? base.deletingPathExtension().lastPathComponent : base.lastPathComponent
        return ["", ".", "..", "/"].contains(name) ? "Archive" : name
    }

    // MARK: - Unpack
    static func unpack(_ state: AppState) {
        let side = state.focusedPanel
        let files = state.filesForOperation(on: side)
        guard !state.isRemotePanel(side), !state.archiveState(for: side).isInsideArchive, !files.isEmpty,
              files.allSatisfy({ !$0.isDirectory && $0.urlValue.isFileURL && ArchiveFormatDetector.detect(url: $0.urlValue) != nil }) else {
            ErrorAlertService.show(title: "Unpack", message: "Select one or more local archives.")
            return
        }
        if let target = FileTools.choose(state.url(for: side)) {
            run(files.map(\.urlValue), .smart, target, state)
        }
    }

    // MARK: - Extract
    private func extract(_ mode: ExtractionMode, _ target: URL) {
        Self.run(files.map(\.urlValue), mode, target, state)
    }

    // MARK: - Run
    private static func run(_ urls: [URL], _ mode: ExtractionMode, _ target: URL, _ state: AppState) {
        Task {
            let progress = ProgressPanel.shared
            let show = state.archiveShowExtractProgress
            let handle = ActiveArchiveProcess()
            if show {
                let name = urls.count == 1 ? urls[0].lastPathComponent : "\(urls.count) archives"
                progress.show(archiveName: name, destinationPath: target.path, cancelHandler: { handle.terminate() })
            }
            do {
                for url in urls {
                    if show && progress.isCancelled { break }
                    let callback: ArchiveExtractor.ProgressLine = { line in
                        Task { @MainActor in progress.appendLog(line) }
                    }
                    try await ArchiveManager.shared.unpack(url, into: target, mode: mode, onProgress: show ? callback : nil, processHandle: handle)
                }
                if show { progress.finish(success: !progress.isCancelled) }
            } catch {
                let cancelled = show && progress.isCancelled
                if show { progress.finish(success: false, message: cancelled ? "Cancelled" : error.localizedDescription) }
                if !cancelled { NSApp.presentError(error) }
            }
            await FileTools.refresh(state)
        }
    }
}
