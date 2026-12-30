//
//  ConnToSrvrView+State.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 07.04.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//

import AppKit
import SwiftUI

// MARK: - Draft State
extension ConnToSrvrView {

    // MARK: - Apply a saved profile and load its password
    func applyServerToDraft(_ server: RemoteServer, connectWhenReady: Bool = false) {
        cancelPasswordLoad()
        draft = server
        password = ""
        keepPassword = false
        appliedPassword = ""
        appliedKeepPassword = false
        nameWasManuallyEdited = !server.name.isEmpty && server.name != server.host
        passwordLoadTask = Task { @MainActor in
            let savedPassword = await RemoteServerKeychain.loadPassword(for: server)
            guard !Task.isCancelled else { return }
            password = savedPassword
            keepPassword = !savedPassword.isEmpty
            appliedPassword = savedPassword
            appliedKeepPassword = keepPassword
            passwordLoadTask = nil
            log.debug("[ConnToSrvr] applyServerToDraft host=\(server.host) hasSavedPassword=\(!savedPassword.isEmpty)")
            if connectWhenReady { connectAction() }
        }
    }

    // MARK: - Cancel a superseded password load
    func cancelPasswordLoad() {
        passwordLoadTask?.cancel()
        passwordLoadTask = nil
    }

    // MARK: - Reset the connection draft
    func resetDraftState() {
        cancelPasswordLoad()
        draft = RemoteServer()
        password = ""
        keepPassword = true
        appliedPassword = ""
        appliedKeepPassword = true
        log.debug("[ConnToSrvr] reset draft state")
        nameWasManuallyEdited = false
    }

    func refreshDraftFromStore() {
        guard let fresh = store.servers.first(where: { $0.id == draft.id }) else { return }
        draft = fresh
    }

    func flashSaveIcon(success: Bool) {
        saveFlashIcon = success ? "checkmark.circle.fill" : "xmark.circle.fill"
        saveFlashColor = success ? .green : .red
        showSaveFlash = true

        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            showSaveFlash = false
        }
    }

    func handleHostChanged(_ newValue: String) {
        if !nameWasManuallyEdited || draft.name.isEmpty {
            draft.name = RemoteServerURLParser.parse(newValue)?.host ?? (newValue.contains("://") ? "" : newValue)
        }
    }

    // MARK: - Switch between account types from the picker
    func selectProtocol(_ selection: RemoteProtocol) {
        let previous = draft.remoteProtocol
        guard previous != selection else { return }
        if previous == .s3 || selection == .s3 {
            draft.user = ""
            password = ""
            draft.authType = .password
        }
        draft.remoteProtocol = selection
    }

    // MARK: - Decode a pasted S3 HTTPS endpoint
    @discardableResult
    func applyS3Endpoint() -> Bool {
        let host = draft.host.trimmedConfigurationInput
        guard let endpoint = URLComponents(string: host), endpoint.scheme?.lowercased() == "https",
              let hostname = endpoint.host, !hostname.isEmpty, endpoint.user == nil, endpoint.password == nil,
              endpoint.query == nil, endpoint.fragment == nil, endpoint.path.isEmpty || endpoint.path == "/" else { return false }
        draft.host = hostname
        draft.port = endpoint.port ?? RemoteProtocol.s3.defaultPort
        if draft.name.isEmpty || draft.name == host { draft.name = hostname }
        return true
    }

    // MARK: - Shared Disconnect Notices
    /// Single source for the disconnect banner — was duplicated in
    /// disconnectAction and disconnectServerAction.
    func showDisconnectingBanner(for displayName: String) {
        InAppNoticeCenter.shared.showBanner(
            title: "Disconnecting \(displayName)…",
            message: "The panel is being restored now. The remote session will close in the background.",
            scope: .main, systemImage: "externaldrive.badge.minus", tint: .blue
        )
    }

    // MARK: - Shared Disconnected Toast
    func showDisconnectedToast(for displayName: String) {
        InAppNoticeCenter.shared.showToast(
            "Disconnected from \(displayName)",
            scope: .main, systemImage: "checkmark.circle.fill", tint: .green
        )
    }

}
