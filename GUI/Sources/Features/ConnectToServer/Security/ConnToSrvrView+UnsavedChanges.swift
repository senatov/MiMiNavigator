//
//  ConnToSrvrView+UnsavedChanges.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 30.12.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//
//  Description: Guards unsaved draft edits when switching profiles, starting
//  a new one, or context-connecting another row — offers Save / Discard /
//  Cancel instead of silently dropping the form fields.

import SwiftUI

// MARK: - Pending Draft Exit
enum ConnToSrvrPendingExit: Equatable {
    case select(RemoteServer.ID)
    case newServer
}

// MARK: - Unsaved Changes Guard
extension ConnToSrvrView {

    // MARK: - Dirty Detection
    /// True when the form holds edits that were never persisted.
    /// Compares user-editable fields only — connect results (lastResult,
    /// lastConnected, lastErrorDetail) change on their own after connects
    /// and must never mark the draft dirty.
    var isDraftDirty: Bool {
        if let stored = store.servers.first(where: { $0.id == draft.id }) {
            return draftDiffers(from: stored)
                || password != appliedPassword
                || keepPassword != appliedKeepPassword
        }
        return !draft.host.trimmedConfigurationInput.isEmpty
            || !draft.name.trimmedConfigurationInput.isEmpty
            || !draft.user.trimmedConfigurationInput.isEmpty
            || !draft.remotePath.trimmedConfigurationInput.isEmpty
            || !password.isEmpty
    }

    // MARK: - Field-Level Comparison
    private func draftDiffers(from stored: RemoteServer) -> Bool {
        draft.name != stored.name
            || draft.host != stored.host
            || draft.port != stored.port
            || draft.user != stored.user
            || draft.remotePath != stored.remotePath
            || draft.remoteProtocol != stored.remoteProtocol
            || draft.authType != stored.authType
            || draft.privateKeyPath != stored.privateKeyPath
            || draft.connectOnStart != stored.connectOnStart
            || draft.isAndroidProfile != stored.isAndroidProfile
            || draft.s3Region != stored.s3Region
    }

    // MARK: - Selection Request (intercepted before any state change)
    func requestSelection(_ id: RemoteServer.ID) {
        guard id != selectedID else { return }
        guard !isDraftDirty else {
            pendingExit = .select(id)
            showUnsavedChangesAlert = true
            log.info("[ConnToSrvr] switch blocked by unsaved changes, pending=\(id)")
            return
        }
        selectedID = id
    }

    // MARK: - New Draft Request (plus button)
    func requestNewServer() {
        guard !isDraftDirty else {
            pendingExit = .newServer
            showUnsavedChangesAlert = true
            log.info("[ConnToSrvr] new server blocked by unsaved changes")
            return
        }
        addNewServer()
    }

    // MARK: - Context-Menu Connect Request
    func requestConnect(to server: RemoteServer) {
        guard server.id != selectedID else {
            applyServerToDraft(server, connectWhenReady: true)
            return
        }
        pendingAutoConnect = true
        guard !isDraftDirty else {
            pendingExit = .select(server.id)
            showUnsavedChangesAlert = true
            log.info("[ConnToSrvr] context connect blocked by unsaved changes, pending=\(server.id)")
            return
        }
        selectedID = server.id
    }

    // MARK: - Alert Resolution
    func resolveUnsavedChanges(save: Bool) {
        let exit = pendingExit
        pendingExit = nil
        if save {
            guard saveAction() else {
                pendingAutoConnect = false
                log.warning("[ConnToSrvr] save before switch failed, staying on current draft")
                return
            }
            log.info("[ConnToSrvr] unsaved changes saved before switching")
        } else {
            log.info("[ConnToSrvr] unsaved changes discarded before switching")
        }
        switch exit {
            case .select(let id):
                selectedID = id
            case .newServer:
                pendingAutoConnect = false
                addNewServer()
            case nil:
                pendingAutoConnect = false
        }
    }

    // MARK: - Alert Cancellation
    func cancelUnsavedChanges() {
        log.info("[ConnToSrvr] switch cancelled, keeping unsaved draft")
        pendingExit = nil
        pendingAutoConnect = false
    }
}
