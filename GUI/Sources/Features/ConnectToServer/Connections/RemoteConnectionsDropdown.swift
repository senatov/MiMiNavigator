// RemoteConnectionsDropdown.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Toolbar popup dropdown listing registered (S)FTP connections.

import AppKit
import FileModelKit
import SwiftUI


// MARK: - RemoteConnectionsDropdown
struct RemoteConnectionsDropdown: View {

    let appState: AppState

    @State private var store = RemoteServerStore.shared
    @State private var manager = RemoteConnectionManager.shared
    @State private var isPopoverPresented = false
    private var servers: [RemoteServer] { store.servers }


    // MARK: - Body
    var body: some View {
        Button {
            isPopoverPresented.toggle()
        } label: {
            dropdownLabel
        }
        .buttonStyle(.plain)
        .controlSize(.small)
        .help("Remote connections")
        .popover(isPresented: $isPopoverPresented, arrowEdge: .bottom) {
            RemoteConnectionsPopoverView(
                servers: servers,
                isConnected: { manager.hasConnection(for: $0) },
                onOpen: { server in
                    isPopoverPresented = false
                    navigateActivePanel(to: server)
                },
                onConnect: { server in
                    isPopoverPresented = false
                    connectServer(server)
                },
                onDisconnect: { server in
                    isPopoverPresented = false
                    disconnectServer(server)
                },
                onManage: {
                    isPopoverPresented = false
                    ConnectToServerCoordinator.shared.open()
                }
            )
        }
    }


    // MARK: - Dropdown Label (collapsed state)
    private var dropdownLabel: some View {
        let activeCount = servers.filter { manager.hasConnection(for: $0) }.count
        return HStack(spacing: 5) {
            ConnectionStatusIcon(kind: .antenna, isActive: activeCount > 0)
            Text(activeCount > 0 ? "Connections · \(activeCount)" : "Connections")
                .font(.callout)
                .foregroundStyle(Color.primary.opacity(0.92))
                .lineLimit(1)
        }
        .topDropdownLabelSurface()
    }


    // MARK: - Connect
    private func connectServer(_ server: RemoteServer) {
        let freshStorePath = store.servers.first(where: { $0.id == server.id })?.remotePath
        log.info("[DropdownConnect] connect server='\(server.displayName)' remotePath='\(server.remotePath)' store.remotePath='\(freshStorePath ?? "<missing>")'")
        guard let operationLease = ProgressOperationGate.shared.acquire("connect", scope: .connectToServer) else { return }
        showConnectProgress(server: server)
        let progress = ProgressPanel.shared
        let presentation = progress.presentationID
        Task {
            defer { ProgressOperationGate.shared.release(operationLease) }
            let password = await RemoteServerKeychain.loadPassword(for: server)
            guard progress.presentationID == presentation, !progress.isCancelled else { return }
            guard store.servers.contains(server) else {
                progress.hide()
                return
            }
            let requiresPassword = server.remoteProtocol != .sftp || server.authType == .password
            guard !requiresPassword || !password.isEmpty else {
                progress.hide()
                ConnectToServerCoordinator.shared.openWithFocus(serverID: server.id, field: "password")
                return
            }
            progress.appendLog("Connecting…")
            await manager.connect(to: server, password: password, activatesPanel: false)
            guard progress.presentationID == presentation, !progress.isCancelled else { return }
            if manager.hasConnection(for: server) {
                handleConnectSuccess(server)
            } else {
                handleConnectFailure(server)
            }
        }
    }


    // MARK: - Connect Success
    private func handleConnectSuccess(_ server: RemoteServer) {
        let pp = ProgressPanel.shared
        pp.appendLog("✅ Authentication successful")
        pp.appendLog("Session established with \(server.host):\(server.port)")
        pp.appendLog("Remote path: \(server.remotePath.isEmpty ? "/" : server.remotePath)")
        pp.finish(success: true, message: "Connected — \(server.displayName)")
        if let conn = manager.connection(for: server) {
            log.info("[DropdownConnect] success \(server.displayName) connection currentPath='\(conn.currentPath)' mountPath='\(conn.provider.mountPath)' server.remotePath='\(server.remotePath)'")
        } else {
            log.warning("[DropdownConnect] success \(server.displayName) but connection(for:) returned nil remotePath='\(server.remotePath)'")
        }
        log.info("[DropdownConnect] success \(server.displayName)")
        navigateActivePanel(to: server)
    }


    // MARK: - Connect Failure
    private func handleConnectFailure(_ server: RemoteServer) {
        let refreshed = RemoteServerStore.shared.servers.first(where: { $0.id == server.id }) ?? server
        let result = refreshed.lastResult
        let detail = refreshed.lastErrorDetail ?? result.rawValue
        let summary = ConnectionErrorFormatter.summary(result: result, detail: detail, server: server)
        let pp = ProgressPanel.shared
        pp.appendLog("❌ Connection failed: \(result.rawValue)")
        pp.appendLog("Detail:")
        ConnectionErrorFormatter.logLines(from: detail).forEach { pp.appendLog($0) }
        if result == .authFailed {
            pp.appendLog("Hint: check username/password or key path")
        } else if result == .timeout {
            pp.appendLog("Hint: host unreachable or firewall blocking port \(server.port)")
        } else if result == .refused {
            pp.appendLog("Hint: \(server.remoteProtocol.rawValue) service not running on \(server.host):\(server.port)")
        }
        pp.finish(success: false, message: "Failed — \(summary)")
        InAppNoticeCenter.shared.showError(
            title: "Connection Failed",
            message: "\(server.remoteProtocol.rawValue) · \(server.host):\(server.port)\n\(detail)"
        )
        log.warning("[DropdownConnect] failed \(server.displayName): \(detail)")

        if result == .authFailed {
            ConnectToServerCoordinator.shared.openWithFocus(serverID: server.id, field: "password")
        }
    }


    // MARK: - Show Connect Progress (verbose)
    private func showConnectProgress(server: RemoteServer) {
        let pp = ProgressPanel.shared
        pp.show(
            icon: "link",
            title: "Connecting to \(server.displayName)…",
            status: "\(server.remoteProtocol.rawValue) → \(server.host):\(server.port)"
        )
        pp.appendLog("Protocol: \(server.remoteProtocol.rawValue)")
        pp.appendLog("Host: \(server.host)")
        pp.appendLog("Port: \(server.port)")
        pp.appendLog("User: \(server.user.isEmpty ? "(none)" : server.user)")
        pp.appendLog("Auth: \(server.authType.rawValue)")
        pp.appendLog("Remote path: \(server.remotePath.isEmpty ? "/" : server.remotePath)")
        pp.appendLog("Loading saved credentials…")
    }


    // MARK: - Navigate Active Panel
    private func navigateActivePanel(to server: RemoteServer) {
        guard let conn = manager.connection(for: server) else {
            let byID = manager.connections.first(where: { $0.server.id == server.id })
            log.warning("[DropdownConnect] navigateActivePanel no match for '\(server.displayName)' remotePath='\(server.remotePath)' byID=\(byID != nil) connections=\(manager.connections.count)")
            if let byID {
                log.info("[DropdownConnect] navigateActivePanel falling back to id match currentPath='\(byID.currentPath)' mountPath='\(byID.provider.mountPath)'")
                manager.setActive(id: byID.id)
            }
            return
        }
        log.info("[DropdownConnect] navigateActivePanel '\(server.displayName)' → setActive id=\(conn.id.uuidString.prefix(8)) currentPath='\(conn.currentPath)' mountPath='\(conn.provider.mountPath)'")
        manager.setActive(id: conn.id)
    }

    // MARK: - Disconnect
    private func disconnectServer(_ server: RemoteServer) {
        guard let conn = manager.connection(for: server) else { return }
        guard let operationLease = ProgressOperationGate.shared.acquire("disconnect", scope: .connectToServer) else { return }

        let pp = ProgressPanel.shared
        pp.show(
            icon: "xmark.circle",
            title: "Disconnecting \(server.displayName)…",
            status: "Closing \(server.remoteProtocol.rawValue) session"
        )
        pp.appendLog("Host: \(server.host):\(server.port)")
        pp.appendLog("Session ID: \(conn.id)")
        pp.appendLog("Disconnecting…")

        Task {
            defer { ProgressOperationGate.shared.release(operationLease) }
            let disconnectedMountPath = conn.provider.mountPath
            await fallbackPanelsFromServer(server, disconnectedMountPath: disconnectedMountPath)
            pp.appendLog("Panels restored from history")
            await manager.disconnect(id: conn.id)
            pp.appendLog("Session closed")
            pp.finish(success: true, message: "Disconnected from \(server.displayName)")
            log.info("[DropdownDisconnect] \(server.displayName)")
        }
    }


    // MARK: - Fallback all panels showing this server
    private func fallbackPanelsFromServer(_ server: RemoteServer, disconnectedMountPath: String) async {
        let scheme = server.remoteProtocol.urlScheme
        let host = server.host.lowercased()

        for side in FavPanelSide.allCases {
            let panelURL = side == .left ? appState.leftURL : appState.rightURL
            guard isURLMatchingServer(panelURL, scheme: scheme, host: host, mountPath: disconnectedMountPath) else { continue }
            await restorePanelAfterDisconnect(side, server: server, disconnectedMountPath: disconnectedMountPath)
            log.info("[DropdownFallback] \(side) restored from \(server.displayName)")
        }
    }


    // MARK: - URL Matching
    private func isURLMatchingServer(_ url: URL, scheme: String, host: String, mountPath: String) -> Bool {
        if url.scheme?.lowercased() == scheme && url.host?.lowercased() == host { return true }
        return urlMatchesMountPath(url, mountPath: mountPath)
    }

    private func urlMatchesMountPath(_ url: URL, mountPath: String) -> Bool {
        guard !mountPath.isEmpty, mountPath.hasPrefix("/") else { return false }
        let panelPath = NSString(string: url.path).standardizingPath
        let normalizedMountPath = NSString(string: mountPath).standardizingPath
        return panelPath == normalizedMountPath || panelPath.hasPrefix(normalizedMountPath + "/")
    }

    private func restorePanelAfterDisconnect(_ side: FavPanelSide, server: RemoteServer, disconnectedMountPath: String) async {
        if let historyURL = nearestHistoryFallback(for: side, server: server, disconnectedMountPath: disconnectedMountPath) {
            await restorePanel(side, to: historyURL)
            return
        }
        await appState.restoreLocalPath(for: side)
    }

    private func nearestHistoryFallback(for side: FavPanelSide, server: RemoteServer, disconnectedMountPath: String) -> URL? {
        let history = appState.navigationHistory(for: side)
        return history.nearestPreviousEntry { candidate in
            PanelNavigationHistory.canRestoreLocal(candidate) && !isURLMatchingServer(
                candidate,
                scheme: server.remoteProtocol.urlScheme,
                host: server.host.lowercased(),
                mountPath: disconnectedMountPath
            )
        }
    }

    private func restorePanel(_ side: FavPanelSide, to url: URL) async {
        await appState.navigateToDirectory(AppState.pathString(for: url), on: side)
    }

}

// MARK: - Connection Status Icon
private struct ConnectionStatusIcon: View {
    enum Kind {
        case antenna
        case lamp
    }
    let kind: Kind
    let isActive: Bool

    // MARK: - Body
    var body: some View {
        Image(nsImage: iconImage)
            .renderingMode(.original)
            .frame(width: kind == .antenna ? 15 : 12, height: 15)
    }

    private var iconImage: NSImage {
        switch kind {
            case .antenna:
                return Self.coloredSymbol(
                    named: "antenna.radiowaves.left.and.right",
                    color: statusColor
                )
            case .lamp:
                return Self.lampImage(color: statusColor)
        }
    }

    private var statusColor: NSColor {
        isActive
            ? #colorLiteral(red: 0.235, green: 0.555, blue: 0.325, alpha: 1)
            : .systemGray
    }

    // MARK: - Colored Symbol
    private static func coloredSymbol(named name: String, color: NSColor) -> NSImage {
        let configuration = NSImage.SymbolConfiguration(pointSize: 14, weight: .light)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) ?? NSImage(size: NSSize(width: 15, height: 15))
        image.isTemplate = false
        return image
    }

    // MARK: - Lamp Image
    private static func lampImage(color: NSColor) -> NSImage {
        let size = NSSize(width: 12, height: 12)
        let image = NSImage(size: size, flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 2, dy: 2)).fill()
            return true
        }
        image.isTemplate = false
        return image
    }
}
