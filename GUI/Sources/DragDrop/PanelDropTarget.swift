import AppKit
import FileModelKit

// MARK: - Panel Drop Target
struct PanelDropTarget: Equatable {
    // MARK: - Kind
    enum Kind { case background, directory, parent }
    let side: FavPanelSide
    let url: URL
    let kind: Kind
    var isParent: Bool { kind == .parent }
}

// MARK: - Drop Resolution
extension DragDropManager {
    // MARK: - Resolve Pointer Target
    func target(at point: NSPoint, in window: NSWindow, appState: AppState) -> PanelDropTarget? {
        for side in [FavPanelSide.left, .right] {
            let button = side == .left ? leftParentButton : rightParentButton
            guard let button, button.window === window, !button.isHiddenOrHasHiddenAncestor,
                  button.bounds.contains(button.convert(point, from: nil)) else { continue }
            let state = appState.archiveState(for: side)
            let current = appState.url(for: side)
            let atRoot = state.isInsideArchive && state.isAtArchiveRoot(currentPath: current.path)
            guard let url = DragDropTargetResolver.parentDestination(
                currentURL: current, archiveURLAtRoot: atRoot ? state.archiveURL : nil
            ) else { return nil }
            return PanelDropTarget(side: side, url: url, kind: .parent)
        }
        guard let overlay = dragOverlays.allObjects.first(where: {
            $0.window === window && !$0.isHiddenOrHasHiddenAncestor && $0.panelFrameInWindowCoordinates().contains(point)
        }), let side = overlay.panelSide else { return nil }
        if let file = overlay.fileAtWindowPoint(point),
           !ParentDirectoryEntry.isParentEntry(file), file.isDirectory || file.isSymbolicDirectory {
            let url = appState.remoteURL(for: file.pathStr, on: side) ?? file.urlValue
            return PanelDropTarget(side: side, url: url, kind: .directory)
        }
        return PanelDropTarget(side: side, url: appState.url(for: side), kind: .background)
    }

    // MARK: - Reject Recursive Transfers
    nonisolated static func canTransfer(sourceURLs: [URL], destination: URL) -> Bool {
        guard !sourceURLs.isEmpty, !isNoOpTransfer(sourceURLs: sourceURLs, destination: destination) else { return false }
        let remote = AppState.isRemotePath(destination)
        let path = remote ? destination.standardized.path : destination.standardizedFileURL.path
        return !sourceURLs.contains { source in
            guard AppState.isRemotePath(source) == remote else { return false }
            if remote && AppState.remoteOrigin(from: source.absoluteString) != AppState.remoteOrigin(from: destination.absoluteString) {
                return false
            }
            let root = remote ? source.standardized.path : source.standardizedFileURL.path
            return path == root || root == "/" || path.hasPrefix(root + "/")
        }
    }
}
