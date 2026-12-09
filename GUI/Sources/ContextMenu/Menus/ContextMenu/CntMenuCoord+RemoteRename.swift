import FileModelKit
import Foundation

// MARK: - Remote Rename
extension CntMenuCoord {
    // MARK: - Rename and Refresh
    func performRemoteRename(file: CustomFile, newName: String, panel: FavPanelSide, panelURL: URL, appState: AppState) async throws {
        guard file.nameStr != newName else { return }
        guard !file.isParentEntry, !newName.isEmpty, newName != ".", newName != "..",
              !newName.contains("/"), !newName.contains("\0") else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let provider = try RemoteConnectionManager.shared.requireConnection(for: panelURL).provider
        let parentPath = (file.pathStr as NSString).deletingLastPathComponent
        let newPath = parentPath == "/" ? "/\(newName)" : "\(parentPath)/\(newName)"
        guard let oldURL = AppState.remoteURL(for: file.pathStr, relativeTo: panelURL),
              let newURL = AppState.remoteURL(for: newPath, relativeTo: panelURL) else {
            throw RemoteProviderError.invalidURL
        }
        switch provider {
            case let sftp as SFTPFileProvider:
                try await sftp.renameItem(at: oldURL.path, to: newURL.path)
            case let webdav as WebDAVFileProvider:
                try await webdav.move(from: oldURL.path, to: newURL.path, isDirectory: file.isDirectory)
            default:
                throw RemoteProviderError.notImplemented
        }
        for side in [FavPanelSide.left, .right] where appState.url(for: side) == panelURL {
            await appState.refreshRemoteFiles(for: side)
        }
        if appState.url(for: panel) == panelURL {
            appState.selectFileByName(newName, on: panel)
        }
        FileOperationOutcomePresenter.success(.rename, resultURL: newURL, displayName: newName, sourceURLs: [oldURL])
    }
}
