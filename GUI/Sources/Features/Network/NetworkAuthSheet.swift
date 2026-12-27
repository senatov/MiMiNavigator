// NetworkAuthSheet.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 21.02.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Modal sheet for entering SMB/FTP/SFTP credentials.
//              Saves to Keychain on confirm, calls onAuthenticated to retry share fetch.

import SwiftUI
import NetworkKit

// MARK: - Auth sheet: user + password entry for a network host
struct NetworkAuthSheet: View {

    let host: NetworkHost
    var onAuthenticated: () -> Void
    var onCancel: () -> Void

    @State private var username: String = ""
    @State private var password: String = ""
    @State private var saveFailed = false
    @State private var isSaving: Bool = false
    @State private var isPasswordVisible: Bool = false
    @FocusState private var focusedField: Field?

    enum Field { case username, password }

    private var canConfirm: Bool {
        !username.isEmpty && !isSaving
    }

    private var resolvedFocusField: Field {
        username.isEmpty ? .username : .password
    }

    private var passwordPrompt: String {
        "Required"
    }

    // MARK: - Prefill Untouched Fields
    private func prefill() async {
        focusedField = resolvedFocusField
        guard let saved = await NetworkAuthService.load(for: host.hostName),
              !Task.isCancelled, username.isEmpty, password.isEmpty, !isSaving else { return }
        username = saved.user
        password = saved.password
        focusedField = resolvedFocusField
    }

    // MARK: - Save + callback
    private func confirm() {
        let trimmedUsername = username.trimmedConfigurationInput
        guard !trimmedUsername.isEmpty, !isSaving else { return }
        username = trimmedUsername
        isSaving = true
        let creds = NetworkCredentials(user: trimmedUsername, password: password)
        Task {
            let saved = await NetworkAuthService.save(creds, for: host.hostName)
            isSaving = false
            if saved { onAuthenticated() } else { saveFailed = true }
        }
    }

    // MARK: -
    var body: some View {
        VStack(spacing: NetworkAuthSheetLayout.sectionSpacing) {
            NetworkAuthHostCard(host: host)
            NetworkAuthCredentialsSection(
                username: $username,
                password: $password,
                isPasswordVisible: $isPasswordVisible,
                focusedField: $focusedField,
                passwordPrompt: passwordPrompt,
                onConfirm: confirm
            )
            NetworkAuthButtonRow(
                canConfirm: canConfirm,
                isSaving: isSaving,
                onCancel: onCancel,
                onConfirm: confirm
            )
        }
        .frame(width: NetworkAuthSheetLayout.dialogWidth)
        .keyboardFocusSection()
        .padding(.vertical, 2)
        .dialogWindowSurface(cornerRadius: NetworkAuthSheetLayout.cornerRadius)
        .overlay(NetworkAuthSheetGlassStyle.sheetBorder)
        .clipShape(RoundedRectangle(cornerRadius: NetworkAuthSheetLayout.cornerRadius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: NetworkAuthSheetLayout.cornerRadius, style: .continuous))
        .disabled(isSaving)
        .alert("Could not save credentials to Keychain", isPresented: $saveFailed) {
            Button("OK", role: .cancel) {}
        }
        .task(id: host.hostName) { await prefill() }
    }
}
