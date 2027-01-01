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
    let location: MenuLocation
    /// Single local items create archives from ItemOperationsMenu instead.
    var showsCreation = true
    private var directory: URL { location.source }
    var body: some View {
        if showsCreation {
            ArchiveCreationMenu(files: files, panel: panel)
        }
        if files.allSatisfy({ !$0.isDirectory && ArchiveFormatDetector.detect(url: $0.urlValue) != nil }) {
            Menu(contextTitle: "Extract Archive", systemImage: "archivebox") {
                Button("Extract Smartly") { extract(.smart, directory) }
                Button("Extract Here") { extract(.here, directory) }
                Button(files.count == 1 ? "Extract to “\(Self.stem(files[0].urlValue))/”" : "Extract Each to Its Own Folder") { extract(.separate, directory) }
                if let target = location.destination, target.isFileURL, !AppState.isRemotePath(target) {
                    Button("Extract to Other Panel") { extract(.smart, target) }
                }
                Button("Extract to…") {
                    if let target = FileTools.choose(directory) { extract(.smart, target) }
                }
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
            let operationLease = show ? ProgressOperationGate.shared.acquire("archive-extract") : nil
            guard !show || operationLease != nil else { return }
            defer { if let operationLease { ProgressOperationGate.shared.release(operationLease) } }
            let handle = ActiveArchiveProcess()
            if show {
                let name = urls.count == 1 ? urls[0].lastPathComponent : "\(urls.count) archives"
                progress.show(archiveName: name, destinationPath: target.path, cancelHandler: { handle.terminate() })
            }
            var recoveryCancelled = false
            do {
                for url in urls {
                    if show && progress.isCancelled { break }
                    let callback: ArchiveExtractor.ProgressLine = { line in
                        Task { @MainActor in progress.appendLog(line) }
                    }
                    do {
                        try await ArchiveManager.shared.unpack(url, into: target, mode: mode, onProgress: show ? callback : nil, processHandle: handle)
                    } catch {
                        guard ArchiveMismatchResolver.isMismatch(error) else { throw error }
                        guard let renamedURL = await ArchiveMismatchResolver.renamedURL(for: error) else {
                            recoveryCancelled = true
                            break
                        }
                        try await ArchiveManager.shared.unpack(renamedURL, into: target, mode: mode, onProgress: show ? callback : nil, processHandle: handle)
                    }
                }
                if recoveryCancelled {
                    log.warning("[Archive] extraction recovery cancelled")
                    if show {
                        progress.finish(success: false, message: "❌ \(L10n.ArchiveMismatch.cancelled)")
                    } else {
                        ErrorAlertService.show(
                            title: L10n.ArchiveMismatch.title,
                            message: L10n.ArchiveMismatch.cancelled,
                            style: .warning
                        )
                    }
                } else if show {
                    progress.finish(success: !progress.isCancelled)
                }
            } catch {
                let cancelled = show && progress.isCancelled
                if case ArchiveManagerError.corruptedArchive(let damagedURL, let report) = error, !cancelled {
                    if show { progress.finish(success: false, message: "❌ \(L10n.ArchiveDamage.progress)") }
                    ErrorAlertService.showAlert(
                        title: L10n.ArchiveDamage.title,
                        message: report.diagnosticMessage(archiveName: damagedURL.lastPathComponent),
                        explainWithAI: true
                    )
                } else {
                    if show { progress.finish(success: false, message: cancelled ? "Cancelled" : error.localizedDescription) }
                    if !cancelled { NSApp.presentError(error) }
                }
            }
            await FileTools.refresh(state)
        }
    }
}
