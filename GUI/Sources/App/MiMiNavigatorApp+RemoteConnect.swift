// MiMiNavigatorApp+RemoteConnect.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Remote connection callbacks (connect, activate, disconnect, network navigate).
//   Split from MiMiNavigatorApp.swift to stay under the 400-line limit and to centralize
//   connection-flow diagnostics for Remote Path tracing.

import AppKit
import FileModelKit
import NetworkKit
import SwiftUI

// MARK: - Remote Connect Callbacks
extension MiMiNavigatorApp {

    // MARK: - Connection Diagnostic Description
    /// Compact snapshot of every path source involved in activation:
    /// connect-time server copy, live currentPath, provider mountPath, fresh store profile.
    private func describeConnection(_ connection: RemoteConnection) -> String {
        let storePath = RemoteServerStore.shared.servers.first(where: { $0.id == connection.server.id })?.remotePath
        return "id=\(connection.id.uuidString.prefix(8)) server.remotePath='\(connection.server.remotePath)' currentPath='\(connection.currentPath)' mountPath='\(connection.provider.mountPath)' store.remotePath='\(storePath ?? "<missing>")'"
    }

    // MARK: - Disconnect
    func handleRemoteDisconnect() async {
        log.info("[Connect] disconnect left='\(appState.leftURL.absoluteString)' right='\(appState.rightURL.absoluteString)'")
        if AppState.isRemotePath(appState.leftURL) {
            await appState.restoreLocalPath(for: FavPanelSide.left)
        }
        if AppState.isRemotePath(appState.rightURL) {
            await appState.restoreLocalPath(for: FavPanelSide.right)
        }
        await AppState.cleanupStaleAppManagedMounts()
    }

    // MARK: - Connect Callback (from Connect to Server dialog)
    func handleRemoteConnect(url: URL, password: String) async {
        let trace = OperationTrace("conn.callback")
        defer { trace.finish() }
        let side = appState.focusedPanel
        log.info("[Connect] callback url='\(url.absoluteString)' path='\(url.path)' passwordEmpty=\(password.isEmpty) side=\(side)")
        let connectURL = buildAuthenticatedConnectURL(from: url, password: password)
        let scheme = url.scheme ?? ""
        if scheme == "smb" || scheme == "afp" {
            if scheme == "smb",
               let activeConnection = RemoteConnectionManager.shared.activeConnection,
               activeConnection.server.remoteProtocol == .smb,
               let mountedURL = resolvedMountedOrRemoteURL(from: activeConnection.provider.mountPath)
            {
                log.info("[Connect] smb reuse active mountPath='\(activeConnection.provider.mountPath)'")
                await navigatePanel(to: mountedURL, for: side)
                return
            }
            await connectMountedShare(connectURL, for: side)
            return
        }
        if PathUtils.isRemoteURL(url) {
            await connectRemoteProvider(for: side)
        } else {
            log.warning("[Connect] callback url is not remote, no panel navigation url='\(url.absoluteString)'")
        }
    }

    // MARK: - Authenticated Connect URL
    private func buildAuthenticatedConnectURL(from url: URL, password: String) -> URL {
        guard !password.isEmpty,
            var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else {
            return url
        }
        if components.user == nil || components.user?.isEmpty == true {
            components.user = "guest"
        }
        components.password = password
        return components.url ?? url
    }

    // MARK: - SMB Mount Share
    private func connectMountedShare(_ url: URL, for side: FavPanelSide) async {
        do {
            let mountedURL = try await SMBMounter.shared.mountShareResult(url)
            NetworkVisit.record(url)
            await navigatePanel(to: mountedURL, for: side)
        } catch {
            log.error("[SMB] mount failed host='\(url.host ?? "")' path='\(url.path)' error='\(error.localizedDescription)'")
        }
    }

    // MARK: - Navigate Panel to Active Remote Provider
    private func connectRemoteProvider(for side: FavPanelSide) async {
        let manager = RemoteConnectionManager.shared
        guard manager.isConnected, let conn = manager.activeConnection else {
            log.warning("[Connect] connectRemoteProvider no active connection side=\(side)")
            return
        }
        log.info("[Connect] connectRemoteProvider \(describeConnection(conn))")
        guard let remoteURL = resolvedMountedOrRemoteURL(from: conn.provider.mountPath) else {
            log.error("[ConnectToServer] bad mountPath URL: \(conn.provider.mountPath)")
            return
        }
        log.info("[Connect] connectRemoteProvider target='\(remoteURL.absoluteString)' path='\(remoteURL.path)' side=\(side)")
        await navigatePanel(to: remoteURL, for: side)
    }

    // MARK: - Network Neighborhood Navigate
    func handleNetworkNavigate(_ shareURL: URL) async {
        let side = appState.focusedPanel
        log.info("[Network] navigate url='\(shareURL.absoluteString)' side=\(side)")
        if shareURL.isFileURL {
            await navigatePanel(to: shareURL, for: side)
            NetworkNeighborhoodCoordinator.shared.close()
            return
        }
        do {
            let mountedURL = try await SMBMounter.shared.mountShareResult(shareURL)
            NetworkVisit.record(shareURL)
            await navigatePanel(to: mountedURL, for: side)
            NetworkNeighborhoodCoordinator.shared.close()
        } catch {
            log.error("[Network] mount failed host='\(shareURL.host ?? "")' path='\(shareURL.path)' error='\(error.localizedDescription)'")
            NetworkNeighborhoodCoordinator.shared.showMountFailure(for: shareURL, error: error)
        }
    }

    // MARK: - Activated Connection → Panel Navigation
    /// Called on every connection activation (fresh connect, dropdown open, reuse, startup).
    /// Logs all path sources so a wrong initial directory is traceable end to end.
    func handleActivatedConnection(_ connection: RemoteConnection) async {
        let trace = OperationTrace("conn.activate")
        defer { trace.finish() }
        log.info("[Connect] activated \(describeConnection(connection))")
        guard let targetURL = resolvedMountedOrRemoteURL(from: connection.provider.mountPath) else {
            log.error("[ConnectToServer] bad activated mountPath: \(connection.provider.mountPath)")
            return
        }
        let side = appState.focusedPanel
        log.info("[Connect] activated target='\(targetURL.absoluteString)' path='\(targetURL.path)' side=\(side) focusedPath='\(appState.path(for: side))'")
        await navigatePanel(to: targetURL, for: side)
    }

    // MARK: - Mount Path → URL
    private func resolvedMountedOrRemoteURL(from mountPath: String) -> URL? {
        guard !mountPath.isEmpty else { return nil }
        if mountPath.hasPrefix("/") {
            return URL(fileURLWithPath: mountPath, isDirectory: true)
        }
        return URL(string: mountPath)
    }

    // MARK: - Panel Navigation
    private func navigatePanel(to url: URL, for side: FavPanelSide) async {
        log.info("[Connect] navigatePanel side=\(side) url='\(url.absoluteString)' isRemote=\(AppState.isRemotePath(url))")
        if AppState.isRemotePath(url) {
            await appState.navigateToDirectory(url.absoluteString, on: side)
        } else {
            await appState.navigateToDirectory(url.path, on: side)
        }
    }
}
