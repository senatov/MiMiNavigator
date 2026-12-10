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

        bootstrapPasswordIndexFileIfNeeded()

        let identityQuery = passwordIdentityQuery(for: server)
        let updateAttributes = passwordUpdateAttributes(password, for: server)
        let updateStatus = SecItemUpdate(identityQuery as CFDictionary, updateAttributes as CFDictionary)
        let status = updateStatus == errSecItemNotFound
            ? SecItemAdd(passwordWriteQuery(password, for: server) as CFDictionary, nil)
            : updateStatus
        if status == errSecSuccess {
            passwordMutationGeneration &+= 1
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

    // MARK: - Load the remote password synchronously
    static func loadPassword(for server: RemoteServer) -> String {
        bootstrapPasswordIndexFileIfNeeded()

        if let cachedPassword = cachedPassword(for: server) {
            log.debug("[Keychain] loaded password from runtime cache for \(endpointDescription(for: server))")
            return cachedPassword
        }

        logPasswordIndexState(for: server)
        return finishPasswordLoad(readPasswordItem(for: server), for: server)
    }

    // MARK: - Load a saved password without blocking the dialog
    static func loadPasswordForDialog(for server: RemoteServer) async -> String {
        while !Task.isCancelled {
            if let password = cachedPassword(for: server) { return password }
            logPasswordIndexState(for: server)
            let generation = passwordMutationGeneration
            let result = await readPasswordInBackground(for: server)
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
        let query = passwordReadQuery(for: server)
        var item: CFTypeRef?
        var status = SecItemCopyMatching(query as CFDictionary, &item)
        var usedLegacyLookup = false
        if status == errSecItemNotFound, server.remoteProtocol != .s3 {
            let legacyQuery = legacyPasswordReadQuery(for: server)
            status = SecItemCopyMatching(legacyQuery as CFDictionary, &item)
            usedLegacyLookup = true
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
            log.info("[Keychain] migrated legacy password to exact endpoint for \(endpointDescription(for: server))")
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
        bootstrapPasswordIndexFileIfNeeded()

        let query = passwordDeleteQuery(for: server)
        let status = SecItemDelete(query as CFDictionary)

        if status == errSecSuccess {
            passwordMutationGeneration &+= 1
            log.info("[Keychain] deleted password for \(endpointDescription(for: server))")
            removeCachedPassword(for: server)
            removePasswordIndex(for: server)
            return
        }

        if status == errSecItemNotFound {
            passwordMutationGeneration &+= 1
            log.info("[Keychain] delete skipped, no saved password for \(endpointDescription(for: server))")
            removeCachedPassword(for: server)
            removePasswordIndex(for: server)
            return
        }

        logKeychainFailure("delete", status: status, server: server)
        updatePasswordIndex(for: server, hasPassword: false, lastError: "delete failed: \(statusDescription(status))")
    }
}
