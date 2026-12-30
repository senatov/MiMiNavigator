//
//  RemoteSrKeyChain+Pwd.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 07.04.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//

import Foundation
import LocalAuthentication
import Security

extension RemoteServerKeychain {

    // MARK: - Save the remote password
    static func savePassword(_ password: String, for server: RemoteServer) {
        guard !password.isEmpty else {
            log.warning("[Keychain] save skipped for \(endpointDescription(for: server)) because password is empty")
            return
        }

        enqueueWrite {
            let status = await writeItem(password, for: server)
            applySave(status, password: password, server: server)
        }
    }

    // MARK: - Update or Insert on a Background Executor
    @concurrent nonisolated private static func writeItem(_ password: String, for server: RemoteServer) async -> OSStatus {
        let trace = OperationTrace("keychain.write")
        defer { trace.finish() }
        let identityQuery = passwordIdentityQuery(for: server)
        let updateAttributes = passwordUpdateAttributes(password, for: server)
        let updateStatus = SecItemUpdate(identityQuery as CFDictionary, updateAttributes as CFDictionary)
        return updateStatus == errSecItemNotFound
            ? SecItemAdd(passwordWriteQuery(password, for: server) as CFDictionary, nil)
            : updateStatus
    }

    // MARK: - Publish Saved Credentials
    private static func applySave(_ status: OSStatus, password: String, server: RemoteServer) {
        if status == errSecSuccess {
            log.info(
                "[Keychain] saved password for \(endpointDescription(for: server)) accessibility=afterFirstUnlock noUserPresence=true"
            )
            cachePassword(password, for: server)
            updatePasswordIndex(for: server, hasPassword: true)
            return
        }

        logKeychainFailure("save", status: status, server: server)
        updatePasswordIndex(for: server, hasPassword: false, lastError: "save failed: \(statusDescription(status))")
    }

    // MARK: - Load Credentials Without Blocking the Main Actor
    static func loadPassword(for server: RemoteServer) async -> String {
        let trace = OperationTrace("keychain.load")
        defer { trace.finish() }
        while !Task.isCancelled {
            await waitForPendingWrites()
            guard !Task.isCancelled else { break }
            if let password = cachedPassword(for: server) { return password }
            logPasswordIndexState(for: server)
            let generation = passwordMutationGeneration
            let start = ContinuousClock.now
            let result = await readPasswordInBackground(for: server)
            let elapsed = start.duration(to: .now)
            if elapsed > .milliseconds(250) {
                log.warning("[Keychain] slow background read elapsed=\(elapsed) status=\(result.status) endpoint='\(endpointKey(for: server))' legacy=\(result.usedLegacyLookup)")
            }
            guard !Task.isCancelled else { break }
            guard generation == passwordMutationGeneration else { continue }
            return cachedPassword(for: server) ?? finishPasswordLoad(result, for: server)
        }
        return ""
    }

    // MARK: - Read Keychain on a background executor
    @concurrent nonisolated private static func readPasswordInBackground(for server: RemoteServer) async
        -> (status: OSStatus, data: Data?, usedLegacyLookup: Bool)
    {
        readPasswordItem(for: server)
    }

    // MARK: - Read the exact endpoint and try legacy credentials if needed
    nonisolated private static func readPasswordItem(for server: RemoteServer)
        -> (status: OSStatus, data: Data?, usedLegacyLookup: Bool)
    {
        let trace = OperationTrace("keychain.read")
        defer { trace.finish() }
        let query = passwordReadQuery(for: server)
        var item: CFTypeRef?
        let exactStart = ContinuousClock.now
        var status = SecItemCopyMatching(query as CFDictionary, &item)
        let exactElapsed = exactStart.duration(to: .now)
        var usedLegacyLookup = false
        if status == errSecItemNotFound, server.remoteProtocol != .s3 {
            let legacyQuery = legacyPasswordReadQuery(for: server)
            let legacyStart = ContinuousClock.now
            status = SecItemCopyMatching(legacyQuery as CFDictionary, &item)
            usedLegacyLookup = true
            log.debug("[Keychain] legacy fallback elapsed=\(legacyStart.duration(to: .now)) status=\(status) endpoint='\(endpointKey(for: server))'")
        }
        if exactElapsed > .milliseconds(250) {
            log.debug("[Keychain] exact read elapsed=\(exactElapsed) status=\(status) endpoint='\(endpointKey(for: server))'")
        }
        return (status, item as? Data, usedLegacyLookup)
    }

    // MARK: - Apply the Keychain result to the credential cache and index
    private static func finishPasswordLoad(
        _ result: (status: OSStatus, data: Data?, usedLegacyLookup: Bool), for server: RemoteServer
    ) -> String {
        let status = result.status
        if result.usedLegacyLookup {
            log.info("[Keychain] exact endpoint miss, legacy lookup status=\(statusDescription(status)) for \(endpointDescription(for: server))")
        }
        guard status == errSecSuccess else {
            handleLoadFailure(status, for: server)
            return ""
        }
        guard let data = result.data else {
            log.error("[Keychain] load returned unexpected payload for \(endpointDescription(for: server))")
            updatePasswordIndex(for: server, hasPassword: false, lastError: "unexpected payload")
            return ""
        }
        guard let password = String(data: data, encoding: .utf8) else {
            log.error("[Keychain] load returned non-UTF8 password data for \(endpointDescription(for: server))")
            updatePasswordIndex(for: server, hasPassword: false, lastError: "non-UTF8 payload")
            return ""
        }
        if result.usedLegacyLookup {
            savePassword(password, for: server)
        }
        cachePassword(password, for: server)
        updatePasswordIndex(for: server, hasPassword: true, lastLoadAt: Date())
        log.debug(
            "[Keychain] loaded password for \(endpointDescription(for: server)) interactionNotAllowed=true accessibility=afterFirstUnlock"
        )
        return password
    }

    // MARK: - Delete the remote password
    static func deletePassword(for server: RemoteServer) {
        enqueueWrite {
            let status = await deleteItem(for: server)
            applyDeletion(status, server: server)
        }
    }

    // MARK: - Delete on a Background Executor
    @concurrent nonisolated private static func deleteItem(for server: RemoteServer) async -> OSStatus {
        let trace = OperationTrace("keychain.delete")
        defer { trace.finish() }
        return SecItemDelete(passwordDeleteQuery(for: server) as CFDictionary)
    }

    // MARK: - Publish Deletion
    private static func applyDeletion(_ status: OSStatus, server: RemoteServer) {
        if status == errSecSuccess {
            log.info("[Keychain] deleted password for \(endpointDescription(for: server))")
            removeCachedPassword(for: server)
            removePasswordIndex(for: server)
            return
        }

        if status == errSecItemNotFound {
            log.info("[Keychain] delete skipped, no saved password for \(endpointDescription(for: server))")
            removeCachedPassword(for: server)
            removePasswordIndex(for: server)
            return
        }

        logKeychainFailure("delete", status: status, server: server)
        updatePasswordIndex(for: server, hasPassword: false, lastError: "delete failed: \(statusDescription(status))")
    }
}
