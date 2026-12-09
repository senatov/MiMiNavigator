// LibreNMSSettingsSection.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.

import SwiftUI

// MARK: - LibreNMSSettingsSection
struct LibreNMSSettingsSection: View {
    @State private var address = ""
    @State private var token = ""
    @State private var status = ""
    @State private var isTesting = false
    @State private var hasConfiguration = false

    var body: some View {
        SettingsGroupBox {
            VStack(spacing: 0) {
                SettingsRow(label: "LibreNMS server:", help: "HTTPS address of an existing LibreNMS installation") {
                    DialogTextField("https://monitor.example.com", text: $address)
                        .frame(width: 240)
                        .textFieldStyle(.roundedBorder)
                }
                Divider()
                SettingsRow(label: "API token:", help: "Stored in macOS Keychain") {
                    DialogSecureField("LibreNMS API token", text: $token)
                        .frame(width: 240)
                        .textFieldStyle(.roundedBorder)
                }
                Divider()
                SettingsRow(label: "Monitoring:", help: "Show LibreNMS status in Network Neighborhood device info") {
                    HStack(spacing: 10) {
                        Button("Test & Save", action: testAndSave)
                            .disabled(address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || token.isEmpty)
                        if hasConfiguration {
                            Button("Disconnect", action: disconnect)
                        }
                        if isTesting {
                            ProgressView()
                                .controlSize(.small)
                                .accessibilityLabel("Testing LibreNMS connection")
                        }
                    }
                }
                if !status.isEmpty {
                    Text(status)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .accessibilityAddTraits(.updatesFrequently)
                }
            }
            .disabled(isTesting)
        }
        .onAppear(perform: load)
    }

    // MARK: - Load saved settings
    private func load() {
        do {
            guard let configuration = try LibreNMSConfiguration.load() else { return }
            address = configuration.server.absoluteString
            token = configuration.token
            hasConfiguration = true
        } catch {
            status = error.localizedDescription
        }
    }

    // MARK: - Test and save connection
    private func testAndSave() {
        isTesting = true
        status = "Connecting to LibreNMS…"
        Task {
            defer { isTesting = false }
            do {
                let configuration = try LibreNMSConfiguration(serverAddress: address, token: token)
                try await LibreNMSClient(configuration: configuration).testConnection()
                try configuration.save()
                hasConfiguration = true
                status = "LibreNMS connection saved."
            } catch {
                status = error.localizedDescription
            }
        }
    }

    // MARK: - Disconnect
    private func disconnect() {
        do {
            try LibreNMSConfiguration.remove()
            hasConfiguration = false
            address = ""
            token = ""
            status = "LibreNMS disconnected."
        } catch {
            status = error.localizedDescription
        }
    }
}
