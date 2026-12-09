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

    func applyServerToDraft(_ server: RemoteServer) {
        draft = server
        password = RemoteServerKeychain.loadPassword(for: server)
        let hasSavedPassword = !password.isEmpty
        keepPassword = hasSavedPassword
        log.debug("[ConnToSrvr] applyServerToDraft host=\(server.host) hasSavedPassword=\(hasSavedPassword)")
        nameWasManuallyEdited = !server.name.isEmpty && server.name != server.host
    }

    func resetDraftState() {
        draft = RemoteServer()
        password = ""
        keepPassword = true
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

}
