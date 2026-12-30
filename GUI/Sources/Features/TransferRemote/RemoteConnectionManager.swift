//
//  RemoteConnectionManager.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 28.03.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//

import AppKit
import FileModelKit
import Foundation
import UniformTypeIdentifiers

// MARK: - RemoteConnectionManager
@MainActor
@Observable
final class RemoteConnectionManager {

    static let shared = RemoteConnectionManager()

    private(set) var connections: [RemoteConnection] = []
    private(set) var activeConnectionID: UUID?
    var onConnectionActivated: ((RemoteConnection) -> Void)?

    private var autoConnectAttemptedServerIDs: Set<UUID> = []
    private var connectInFlightKeys: Set<String> = []

    var isConnected: Bool {
        !connections.isEmpty
    }

    var activeConnection: RemoteConnection? {
        guard let id = activeConnectionID else { return connections.first }
        return connections.first { $0.id == id }
    }

    private init() {}

    private func connectionKey(for server: RemoteServer) -> String {
        let normalizedHost = Self.normalizeHost(server.host)
        let normalizedPath = Self.normalizeRemotePath(server.remotePath)
        return "\(server.remoteProtocol.rawValue)|\(normalizedHost)|\(server.port)|\(server.remoteURLUser)|\(normalizedPath)"
    }

    private func beginConnectAttempt(for server: RemoteServer, source: String) -> Bool {
        let key = connectionKey(for: server)
        guard !connectInFlightKeys.contains(key) else {
            log.warning("[RemoteConnectionManager] skip duplicate connect source=\(source) server=\(server.displayName) key=\(key)")
            return false
        }

        connectInFlightKeys.insert(key)
        log.debug("[RemoteConnectionManager] begin connect source=\(source) server=\(server.displayName) key=\(key)")
        return true
    }

    private func finishConnectAttempt(for server: RemoteServer, source: String) {
        let key = connectionKey(for: server)
        let removed = connectInFlightKeys.remove(key) != nil
        log.debug("[RemoteConnectionManager] finish connect source=\(source) server=\(server.displayName) removed=\(removed) key=\(key)")
    }

    // MARK: - Password Lookup
    private func loadSavedPassword(for server: RemoteServer) async -> String {
        let password = await RemoteServerKeychain.loadPassword(for: server)
        let hasPassword = !password.isEmpty
        log.debug("[RemoteConnectionManager] keychain lookup server=\(server.displayName) hasPassword=\(hasPassword)")
        return password
    }

    // MARK: - Connection Lookup
    func indexOfConnection(id: UUID) -> Int? {
        connections.firstIndex { $0.id == id }
    }

    func requireActiveConnection(function: String = #function) throws -> RemoteConnection {
        guard let connection = activeConnection else {
            log.warning("\(function) failed: no active connection")
            throw RemoteProviderError.notConnected
        }
        return connection
    }

    private func startPath(for server: RemoteServer) -> String {
        let normalizedPath = Self.normalizeRemotePath(server.remotePath)
        log.debug("[Connect] startPath remotePath='\(server.remotePath)' normalized='\(normalizedPath)'")
        return normalizedPath.isEmpty ? "/" : normalizedPath
    }

    // MARK: - Auto-connect
    @ObservationIgnored private var startupTask: Task<Void, Never>?
    func connectOnStartIfNeeded() async {
        if let startupTask { return await startupTask.value }
        let task = Task { await connectStartupServers() }
        startupTask = task
        await task.value
    }

    // MARK: - Connect Configured Servers
    private func connectStartupServers() async {
        let serversToConnect = RemoteServerStore.shared.servers.filter { shouldAutoConnectOnStart($0) }
        log.info("\(#function) auto-connecting \(serversToConnect.count) server(s)")
        guard !serversToConnect.isEmpty else { return }

        for server in serversToConnect {
            if autoConnectAttemptedServerIDs.contains(server.id) {
                log.debug("[RemoteConnectionManager] auto-connect already processed for \(server.displayName)")
                continue
            }

            autoConnectAttemptedServerIDs.insert(server.id)

            guard supportsAutoConnectOnStart(for: server.remoteProtocol) else {
                let detail = unsupportedProtocolDetail(for: server)
                log.info("[RemoteConnectionManager] auto-connect disabled for \(server.displayName): protocol=\(server.remoteProtocol.rawValue) unsupported")
                updateServerResult(server, result: .error, errorDetail: detail)
                continue
            }

            await connectOnStartIfPossible(server: server)
        }

        log.info(#function + " done")
    }

    private func connectOnStartIfPossible(server: RemoteServer) async {
        guard !requiresDeferredStartupConnect(for: server) else {
            log.info("[RemoteConnectionManager] auto-connect deferred for \(server.displayName): startup connection prerequisites not met")
            return
        }

        let password = await loadSavedPassword(for: server)
        let requiresPassword = server.remoteProtocol != .sftp || server.authType == .password
        guard !requiresPassword || !password.isEmpty else {
            log.info("[RemoteConnectionManager] auto-connect deferred for \(server.displayName): no saved password loaded at startup")
            return
        }

        await connect(to: server, password: password, activatesPanel: false)
        guard !hasConnection(for: server) else { return }
        let refreshed = RemoteServerStore.shared.servers.first(where: { $0.id == server.id }) ?? server
        let detail = refreshed.lastErrorDetail ?? refreshed.lastResult.rawValue
        InAppNoticeCenter.shared.showError(
            title: "Connection Failed",
            message: "\(server.remoteProtocol.rawValue) · \(server.host):\(server.port)\n\(detail)"
        )
    }

    private func supportsAutoConnectOnStart(for proto: RemoteProtocol) -> Bool {
        switch proto {
            case .sftp, .ftp, .smb, .webdav, .s3:
                return true
            default:
                return false
        }
    }

    private func shouldAutoConnectOnStart(_ server: RemoteServer) -> Bool {
        guard server.connectOnStart else { return false }
        guard !connectionIsActive(for: server) else {
            log.debug("[RemoteConnectionManager] auto-connect skipped for \(server.displayName): already connected")
            return false
        }
        return true
    }

    private func connectionIsActive(for server: RemoteServer) -> Bool {
        connection(for: server) != nil
    }

    private func requiresDeferredStartupConnect(for server: RemoteServer) -> Bool {
        guard server.remoteProtocol == .smb else { return false }
        guard Self.firstSMBShareComponent(in: server.remotePath) == nil else { return false }

        log.info("[RemoteConnectionManager] auto-connect deferred for \(server.displayName): SMB path needs share name, path='\(server.remotePath.isEmpty ? "/" : server.remotePath)'")
        return true
    }

    private func unsupportedProtocolDetail(for server: RemoteServer) -> String {
        "Protocol \(server.remoteProtocol.rawValue) is not implemented in this build. host=\(server.host) port=\(server.port) user=\(server.user) path=\(server.remotePath.isEmpty ? "/" : server.remotePath)"
    }

    // MARK: - Connect
    func connect(to server: RemoteServer, password: String, activatesPanel: Bool = true) async {
        log.info("\(#function) \(server.displayName) via \(server.remoteProtocol.rawValue) remotePath='\(server.remotePath)' activatesPanel=\(activatesPanel) passwordEmpty=\(password.isEmpty)")

        guard beginConnectAttempt(for: server, source: #function) else { return }
        defer { finishConnectAttempt(for: server, source: #function) }

        if let existingConnection = connection(for: server) {
            log.info("[Connect] reuse existing id=\(existingConnection.id.uuidString.prefix(8)) currentPath='\(existingConnection.currentPath)' mountPath='\(existingConnection.provider.mountPath)' requestedPath='\(server.remotePath)'")
            setActive(id: existingConnection.id, activatesPanel: activatesPanel)
            return
        }

        if password.isEmpty {
            log.warning("[RemoteConnectionManager] connect requested with empty password for \(server.displayName)")
        }

        guard let provider = createProvider(for: server) else {
            let detail = unsupportedProtocolDetail(for: server)
            log.warning("[RemoteConnectionManager] connect skipped for \(server.displayName): unsupported protocol=\(server.remoteProtocol.rawValue)")
            log.warning("[RemoteConnectionManager] diagnostic: \(detail)")
            updateServerResult(server, result: .error, errorDetail: detail)
            return
        }

        await connectWithNewProvider(provider, to: server, password: password, activatesPanel: activatesPanel)
    }

    private func connectWithNewProvider(
        _ provider: any RemoteFileProvider, to server: RemoteServer, password: String, activatesPanel: Bool
    ) async {
        let trace = OperationTrace("conn:\(server.displayName)", includeMemory: true)
        defer { trace.finish() }
        do {
            log.debug("[RemoteConnectionManager] provider.connect host=\(server.host) port=\(server.port) user=\(server.remoteURLUser) proto=\(server.remoteProtocol.rawValue) remotePath='\(server.remotePath)'")
            try await provider.connect(
                host: server.host,
                port: server.port,
                user: server.user,
                password: password,
                remotePath: server.remotePath
            )

            let connection = makeConnection(server: server, provider: provider)
            log.info("[Connect] established id=\(connection.id.uuidString.prefix(8)) currentPath='\(connection.currentPath)' mountPath='\(provider.mountPath)'")
            appendConnectedServer(connection, originalServer: server, activatesPanel: activatesPanel)
        } catch {
            handleConnectionFailure(error, server: server)
        }
    }

    private func makeConnection(server: RemoteServer, provider: any RemoteFileProvider) -> RemoteConnection {
        let connection = RemoteConnection(id: UUID(), server: server, provider: provider, connectedAt: Date(), currentPath: startPath(for: server))
        log.debug("[Connect] makeConnection server.remotePath='\(server.remotePath)' → currentPath='\(connection.currentPath)'")
        return connection
    }

    private func appendConnectedServer(
        _ connection: RemoteConnection, originalServer: RemoteServer, activatesPanel: Bool
    ) {
        connections.append(connection)
        activeConnectionID = connection.id
        updateServerResult(originalServer, result: .success, errorDetail: nil)
        if activatesPanel { notifyConnectionActivated(connection) }

        log.info("\(#function) connected: \(connection.displayName)")
        log.info("\(#function) id=\(connection.id)")
        log.info("\(#function) total=\(connections.count)")
    }

    private func handleConnectionFailure(_ error: Error, server: RemoteServer) {
        let nsError = error as NSError
        let result = classifyError(error)
        updateServerResult(server, result: result, errorDetail: detailedErrorDescription(error))

        if result == .authFailed {
            log.warning("[RemoteConnectionManager] authentication failed for \(server.displayName); stored password may be missing or invalid")
        }

        log.error("[RemoteConnectionManager] connect FAILED host=\(server.host):\(server.port)")
        log.error("[RemoteConnectionManager] proto=\(server.remoteProtocol.rawValue)")
        log.error("[RemoteConnectionManager] domain=\(nsError.domain) code=\(nsError.code)")
        log.error("[RemoteConnectionManager] classified=\(result.rawValue)")
        log.error("[RemoteConnectionManager] desc=\(nsError.localizedDescription)")
    }

    // MARK: - Disconnect
    func disconnect(id: UUID, manual: Bool = true) async {
        guard let connectionIndex = indexOfConnection(id: id) else { return }

        let connection = connections[connectionIndex]
        removeConnection(at: connectionIndex)
        updateActiveConnectionAfterDisconnect(id: id)
        if manual { disableConnectOnStartAfterManualDisconnect(for: connection.server) }
        await disconnectConnection(connection)
        await AppState.cleanupStaleAppManagedMounts()

        log.info("\(#function) \(connection.displayName)")
        log.info("\(#function) remaining=\(connections.count)")
    }

    private func disconnectConnection(_ connection: RemoteConnection) async {
        await connection.provider.disconnect()
    }

    private func removeConnection(at index: Int) {
        connections.remove(at: index)
    }

    private func updateActiveConnectionAfterDisconnect(id: UUID) {
        guard activeConnectionID == id else { return }
        activeConnectionID = connections.first?.id
    }

    private func disableConnectOnStartAfterManualDisconnect(for server: RemoteServer) {
        guard server.connectOnStart else {
            log.debug("[RemoteConnectionManager] manual disconnect keeps connectOnStart=false for \(server.displayName)")
            return
        }
        var updated = server
        updated.connectOnStart = false
        updated.lastErrorDetail = nil
        RemoteServerStore.shared.update(updated)
        log.info("[RemoteConnectionManager] manual disconnect disabled reconnect on start for \(server.displayName)")
    }

    func disconnectAll() async {
        let connectionsToClose = connections
        connections.removeAll()
        activeConnectionID = nil
        for connection in connectionsToClose {
            await disconnectConnection(connection)
        }
        await AppState.cleanupStaleAppManagedMounts()
        log.info("\(#function) all closed")
    }

    // MARK: - Active connection
    func setActive(id: UUID, activatesPanel: Bool = true) {
        guard connections.contains(where: { $0.id == id }) else { return }
        activeConnectionID = id
        guard activatesPanel else {
            log.debug("[RemoteConnectionManager] active connection changed silently id=\(id)")
            return
        }
        guard let connection = connections.first(where: { $0.id == id }) else { return }
        notifyConnectionActivated(connection)
    }

    func hasConnection(for server: RemoteServer) -> Bool {
        connection(for: server) != nil
    }

    func isConnected(to server: RemoteServer) -> Bool {
        hasConnection(for: server) || hasMountedSystemConnection(for: server)
    }

    func connection(for server: RemoteServer) -> RemoteConnection? {
        let normalizedServerHost = Self.normalizeHost(server.host)
        let normalizedServerPath = Self.normalizeRemotePath(server.remotePath)

        return connections.first { connection in
            if server.remoteProtocol == .s3 {
                return connection.server.remoteProtocol == .s3 && connection.server.id == server.id
            }
            let normalizedConnectionHost = Self.normalizeHost(connection.server.host)
            let normalizedConnectionPath = Self.normalizeRemotePath(connection.server.remotePath)

            return normalizedConnectionHost == normalizedServerHost
                && connection.server.port == server.port
                && connection.server.remoteProtocol == server.remoteProtocol
                && connection.server.user == server.user
                && normalizedConnectionPath == normalizedServerPath
        }
    }

    private func hasMountedSystemConnection(for server: RemoteServer) -> Bool {
        guard server.remoteProtocol == .smb else { return false }
        return expectedSMBMountPointPaths(for: server).contains(where: Self.isSMBMounted(atPath:))
    }

    func updateCurrentPath(_ path: String, for connectionID: UUID) {
        guard let index = indexOfConnection(id: connectionID) else { return }
        connections[index].currentPath = path
    }

    private func notifyConnectionActivated(_ connection: RemoteConnection) {
        let storePath = RemoteServerStore.shared.servers.first(where: { $0.id == connection.server.id })?.remotePath
        log.info("[Connect] notifyActivated id=\(connection.id.uuidString.prefix(8)) server.remotePath='\(connection.server.remotePath)' currentPath='\(connection.currentPath)' mountPath='\(connection.provider.mountPath)' store.remotePath='\(storePath ?? "<missing>")'")
        onConnectionActivated?(connection)
    }

    private func updateServerResult(_ server: RemoteServer, result: ConnectionResult, errorDetail: String?) {
        log.debug("\(#function) \(server.displayName) → \(result.rawValue)")
        let storePath = RemoteServerStore.shared.servers.first(where: { $0.id == server.id })?.remotePath
        log.debug("[Connect] updateServerResult incoming remotePath='\(server.remotePath)' store remotePath='\(storePath ?? "<missing>")' result=\(result.rawValue)")
        var updated = server
        if result == .success {
            updated.lastConnected = Date()
            if let url = server.connectionURL { NetworkVisit.record(url) }
        }
        updated.lastResult = result
        updated.lastErrorDetail = errorDetail

        RemoteServerStore.shared.update(updated)
    }
}
