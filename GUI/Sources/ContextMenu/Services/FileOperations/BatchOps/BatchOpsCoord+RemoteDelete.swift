import FileModelKit
import Foundation

// MARK: - Remote Batch Delete
extension BatchOpsCoord {
    // MARK: - Delete Files
    func performRemoteDelete(files: [CustomFile], source: URL, sourcePanel: FavPanelSide, appState: AppState) async {
        guard let operationLease = ProgressOperationGate.shared.acquire("remote-delete") else { return }
        defer { ProgressOperationGate.shared.release(operationLease) }
        guard let connection = RemoteConnectionManager.shared.connection(for: source) else {
            FileOperationOutcomePresenter.failure(.remoteDelete, message: "No active connection to the remote server.")
            return
        }
        let panel = ProgressPanel.shared
        panel.show(icon: "trash", title: "Deleting remote items", status: "\(files.count) item(s) from remote server")
        var deleted: [CustomFile] = []
        var firstFailure: String?
        for file in files {
            guard !panel.isCancelled else { break }
            do {
                try await connection.provider.deleteItem(at: file.pathStr, recursive: file.isDirectory)
                deleted.append(file)
                panel.appendLog("Deleted: \(file.nameStr)")
            } catch {
                let failure = "\(file.nameStr): \(error.localizedDescription)"
                if firstFailure == nil { firstFailure = failure }
                panel.appendLog("Failed: \(failure)")
                log.error("[BatchOps] remote delete failed: \(failure)")
            }
        }
        let message = "Deleted \(deleted.count) of \(files.count) remote item(s)"
        let success = deleted.count == files.count
        panel.finish(success: success, message: message, autoClose: success)
        if panel.isCancelled {
            FileOperationOutcomePresenter.cancelled(.remoteDelete, message: message)
        } else if success {
            FileOperationOutcomePresenter.success(.remoteDelete, itemCount: deleted.count, sourceURLs: deleted.compactMap { AppState.remoteURL(for: $0.pathStr, relativeTo: source) })
        } else {
            FileOperationOutcomePresenter.failure(.remoteDelete, message: firstFailure ?? message)
        }
        await appState.refreshAndSelectAfterRemoval(removedFiles: deleted, on: sourcePanel)
    }
}
