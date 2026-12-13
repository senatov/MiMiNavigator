// SettingsNetworkPane.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 24.02.2026.
// Copyright © 2026 Senatov. All rights reserved.

import SwiftUI

// MARK: - ════════════════════════════════════════════
// MARK:   Network  (stub — Network pane in ConnectToServer)
// MARK: - ════════════════════════════════════════════

struct SettingsNetworkPane: View {

    @AppStorage("network.cacheMinutes") private var cacheMinutes = 5
    @AppStorage("network.showOffline") private var showOffline = false
    @State private var prefs = UserPreferences.shared
    @State private var fingEnabled = FingLocalAPISettings.isEnabled
    @State private var fingPort = String(FingLocalAPISettings.port)
    @State private var fingAPIKey = FingLocalAPISettings.loadAPIKey()
    @State private var fingStatus = ""
    @State private var isTestingFing = false

    private func prefBinding<T>(_ keyPath: WritableKeyPath<PreferencesSnapshot, T>) -> Binding<T> {
        Binding(
            get: { prefs.snapshot[keyPath: keyPath] },
            set: {
                prefs.snapshot[keyPath: keyPath] = $0
                AppStateProvider.shared?.applyPreferencesFromSnapshot()
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {

            SettingsGroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Discovery").font(.headline)
                    SettingsRow(label: "Device cache:", help: "Show recent devices while Network Neighborhood refreshes.") {
                        Picker("Device cache", selection: $cacheMinutes) {
                            Text("Off").tag(0)
                            ForEach([1, 5, 15, 30, 60], id: \.self) { Text("\($0) min").tag($0) }
                        }.labelsHidden().frame(width: 140)
                    }
                    SettingsRow(label: "Visibility:", help: "Include devices reported offline by the router.") {
                        Toggle("Show offline devices", isOn: $showOffline).toggleStyle(.checkbox)
                    }
                    SettingsRow(label: "History:", help: "Remove last successful network folders from device profiles.") {
                        Button("Clear Connection History") {
                            UserDefaults.standard.removeObject(forKey: NetworkVisit.key)
                            NetworkNeighborhoodProvider.shared.visits = []
                        }
                    }
                }
            }

            SettingsGroupBox {
                VStack(spacing: 0) {
                    SettingsRow(label: "Timeout:", help: "Connection timeout in seconds") {
                        HStack(spacing: 10) {
                            Slider(value: prefBinding(\.networkTimeoutSec), in: 5...60, step: 5)
                                .frame(width: 140)
                            Text("\(Int(prefs.snapshot.networkTimeoutSec)) s")
                                .monospacedDigit().foregroundStyle(SettingsVisualStyle.secondaryText).frame(width: 36)
                        }
                    }
                    Divider()
                    SettingsRow(label: "Retry attempts:", help: "How many times to retry on connection drop") {
                        HStack(spacing: 10) {
                            Slider(value: prefBinding(\.networkRetryCount), in: 0...10, step: 1)
                                .frame(width: 140)
                            Text("\(Int(prefs.snapshot.networkRetryCount))×")
                                .monospacedDigit().foregroundStyle(SettingsVisualStyle.secondaryText).frame(width: 28)
                        }
                    }
                    Divider()
                    SettingsRow(label: "Auto-reconnect:", help: "Try to restore dropped connections automatically") {
                        Toggle("Reconnect automatically", isOn: prefBinding(\.networkAutoReconnect))
                            .toggleStyle(.checkbox)
                    }
                }
            }

            SettingsGroupBox {
                VStack(spacing: 0) {
                    SettingsRow(label: "Fing discovery:", help: "Use Fing Local API to improve LAN device names, types, manufacturers, and models") {
                        Toggle("Use Fing Local API", isOn: $fingEnabled)
                            .toggleStyle(.checkbox)
                            .onChange(of: fingEnabled) { _, value in
                                FingLocalAPISettings.isEnabled = value
                            }
                    }
                    Divider()
                    SettingsRow(label: "Port:", help: "Local API port configured in Fing Desktop or Fing Agent") {
                        DialogTextField("49090", text: $fingPort)
                            .frame(width: 90)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { saveFingSettings() }
                    }
                    Divider()
                    SettingsRow(label: "API key:", help: "Stored securely in macOS Keychain") {
                        DialogSecureField("Fing Local API key", text: $fingAPIKey)
                            .frame(width: 220)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { saveFingSettings() }
                    }
                    Divider()
                    SettingsRow(label: "Connection:", help: "Save the settings and query the local Fing agent") {
                        HStack(spacing: 10) {
                            DownToolbarButtonView(title: "Save & Test", systemImage: "network", iconTint: .blue) { testFingConnection() }
                                .disabled(isTestingFing || fingAPIKey.trimmedConfigurationInput.isEmpty || Int(fingPort.trimmedConfigurationInput) == nil)
                            if isTestingFing {
                                Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90")
                                    .symbolEffect(.pulse, isActive: true)
                                    .foregroundStyle(SettingsVisualStyle.secondaryText)
                                    .accessibilityLabel("Testing Fing connection")
                            }
                            if !fingStatus.isEmpty {
                                Text(fingStatus)
                                    .font(.system(size: 11))
                                    .foregroundStyle(fingStatus.hasPrefix("Connected") ? .green : .secondary)
                                    .lineLimit(2)
                            }
                        }
                    }
                }
            }

            LibreNMSSettingsSection()

            SettingsGroupBox {
                VStack(spacing: 0) {
                    SettingsRow(label: "Passwords:", help: "Save server passwords in macOS Keychain") {
                        Toggle("Save passwords in Keychain", isOn: prefBinding(\.networkSavePasswords))
                            .toggleStyle(.checkbox)
                    }
                    Divider()
                    SettingsRow(label: "Sidebar:", help: "Show connected servers in the Favorites sidebar") {
                        Toggle("Show connected servers in sidebar", isOn: prefBinding(\.networkShowInSidebar))
                            .toggleStyle(.checkbox)
                    }
                }
            }

            // Info row
            HStack(spacing: 8) {
                Image(systemName: "info.circle")
                    .foregroundStyle(SettingsVisualStyle.secondaryText)
                    .font(.system(size: 11))
                Text("Detailed server configuration is available in Connect to Server (⌘K)")
                    .font(.system(size: 11))
                    .foregroundStyle(SettingsVisualStyle.secondaryText)
            }
            .padding(.top, 4)
        }
    }

    // MARK: - Save Fing Settings
    private func saveFingSettings() {
        guard let port = Int(fingPort.trimmedConfigurationInput), (1...65_535).contains(port) else {
            fingStatus = "Invalid port"
            return
        }
        FingLocalAPISettings.port = port
        FingLocalAPISettings.isEnabled = fingEnabled
        FingLocalAPISettings.saveAPIKey(fingAPIKey.trimmedConfigurationInput)
    }

    // MARK: - Test Fing Connection
    private func testFingConnection() {
        saveFingSettings()
        guard Int(fingPort.trimmedConfigurationInput).map({ (1...65_535).contains($0) }) == true else { return }
        isTestingFing = true
        fingStatus = "Connecting…"
        Task {
            do {
                let devices = try await FingLocalAPIClient.shared.fetchDevices()
                fingStatus = "Connected — \(devices.count) devices"
            } catch {
                fingStatus = error.localizedDescription
            }
            isTestingFing = false
        }
    }
}
