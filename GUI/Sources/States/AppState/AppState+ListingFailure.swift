import Citadel
import FileModelKit
import Foundation

// MARK: - Panel Listing Failure
enum PanelListingFailure: String {
    case denied = "Access denied"
    case disconnected = "Server unavailable"
    case unreadable = "Cannot read folder"

    // MARK: - Classify Provider Errors
    static func classify(_ error: Error) -> Self {
        switch error {
        case RemoteProviderError.notConnected, SFTPError.connectionClosed: return .disconnected
        case RemoteProviderError.authFailed: return .denied
        case SFTPError.errorStatus(let status): return classify(status)
        case let status as SFTPMessage.Status:
            switch status.errorCode {
            case .permissionDenied: return .denied
            case .noConnection, .connectionLost: return .disconnected
            default: return .unreadable
            }
        case let failure as URLError:
            switch failure.code {
            case .noPermissionsToReadFile, .userAuthenticationRequired: return .denied
            case .networkConnectionLost, .notConnectedToInternet, .cannotConnectToHost, .cannotFindHost: return .disconnected
            default: return .unreadable
            }
        default:
            let ns = error as NSError
            if ns.domain == NSCocoaErrorDomain && ns.code == NSFileReadNoPermissionError { return .denied }
            if ns.domain == NSPOSIXErrorDomain && [EACCES, EPERM].contains(Int32(ns.code)) { return .denied }
            return .unreadable
        }
    }
}

extension AppState {
    // MARK: - Recover Only the Affected Panel
    func recoverDisconnectedPanel(_ panel: FavPanelSide, target: URL) async {
        let manager = RemoteConnectionManager.shared
        let current = url(for: panel)
        let destination = tabManager(for: panel).activeTab.url
        let lostCurrent = isRemotePanel(panel) && (current == target || manager.connection(for: current) == nil)
        if lostCurrent || destination == target {
            await restoreLocalPath(for: panel)
        }
        let host = target.host ?? "Remote server"
        let message = isRemotePanel(panel) ? host : "\(host) · Local folder: \(url(for: panel).path)"
        InAppNoticeCenter.shared.showBanner(title: PanelListingFailure.disconnected.rawValue, message: message)
    }

    // MARK: - Preserve the Previous Listing on Failed Navigation
    func handleRemoteFailure(_ error: Error, target: URL, panel: FavPanelSide, connection: RemoteConnection) async -> Bool {
        let failure = PanelListingFailure.classify(error)
        if failure == .disconnected {
            let manager = RemoteConnectionManager.shared
            if let live = manager.connection(for: target), live.id != connection.id { return true }
            let original = url(for: panel)
            if connection.provider is SFTPFileProvider {
                await manager.disconnect(id: connection.id, manual: false)
            }
            guard url(for: panel) == original else { return true }
            await recoverDisconnectedPanel(panel, target: target)
            return url(for: panel) != original
        }
        if target == url(for: panel) { self[panel: panel].listingFailure = failure }
        InAppNoticeCenter.shared.showError(title: failure.rawValue, message: "\(target.host ?? "") · \(target.path)")
        return false
    }
}
