import FileModelKit
import Foundation

// MARK: - SFTP Rename
extension CntMenuCoord {
    // MARK: - Rename and Refresh
    func performSFTPRename(file: CustomFile, newName: String, panel: FavPanelSide, panelURL: URL, appState: AppState) async throws {
        guard file.nameStr != newName else { return }
        guard !file.isParentEntry, !newName.isEmpty, newName != ".", newName != "..",
              !newName.contains("/"), !newName.contains("\0") else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        guard let provider = try RemoteConnectionManager.shared.requireConnection(for: panelURL).provider as? SFTPFileProvider else {
            throw RemoteProviderError.notImplemented
        }
        let parentPath = (file.pathStr as NSString).deletingLastPathComponent
        let newPath = parentPath == "/" ? "/\(newName)" : "\(parentPath)/\(newName)"
        guard let oldURL = AppState.remoteURL(for: file.pathStr, relativeTo: panelURL),
              let newURL = AppState.remoteURL(for: newPath, relativeTo: panelURL) else {
            throw RemoteProviderError.invalidURL
        }
        try await provider.renameItem(at: oldURL.path, to: newURL.path)
        for side in [FavPanelSide.left, .right] where appState.url(for: side) == panelURL {
            await appState.refreshRemoteFiles(for: side)
        }
        if appState.url(for: panel) == panelURL {
            appState.selectFileByName(newName, on: panel)
        }
        FileOperationOutcomePresenter.success(.rename, resultURL: newURL, displayName: newName, sourceURLs: [oldURL])
    }
}
