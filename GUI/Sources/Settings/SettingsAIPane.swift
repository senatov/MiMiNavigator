// SettingsAIPane.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Settings pane for the optional AI error explainer.
//   OpenAI-compatible endpoint (preset or custom), model, Keychain-backed
//   API key and a connection test. Fields mirror AIExplainerConfig into
//   @State so the view refreshes; changes write through to MiMiDefaults.

import AppKit
import SwiftUI

// MARK: - Settings AI Pane

struct SettingsAIPane: View {
    @State private var enabled = AIExplainerConfig.enabled
    @State private var preset = AIExplainerConfig.preset
    @State private var baseURL = AIExplainerConfig.baseURL
    @State private var model = AIExplainerConfig.model
    @State private var apiKey = ""
    @State private var isKeyVisible = false
    @State private var statusMessage = ""
    @State private var testing = false

    // MARK: - Body

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SettingsGroupBox {
                Toggle(L10n.AIAssistant.enabledToggle, isOn: $enabled)
                    .onChange(of: enabled) { _, newValue in
                        AIExplainerConfig.enabled = newValue
                    }
            }
            SettingsGroupBox {
                VStack(spacing: 0) {
                    SettingsRow(label: L10n.AIAssistant.presetLabel, help: "Prefills the base URL and model; editing the fields afterwards switches to Custom.", labelWidth: 170) {
                        Picker("", selection: $preset) {
                            ForEach(AIProviderPreset.allCases) { Text($0.title).tag($0) }
                        }
                        .frame(width: 340)
                        .onChange(of: preset) { _, newValue in
                            AIExplainerConfig.apply(preset: newValue)
                            baseURL = AIExplainerConfig.baseURL
                            model = AIExplainerConfig.model
                        }
                    }
                    Divider()
                    SettingsRow(label: L10n.AIAssistant.baseURLLabel, help: "OpenAI-compatible API base, e.g. https://api.mistral.ai/v1 or http://127.0.0.1:11434/v1", labelWidth: 170) {
                        TextField("https://host/v1", text: $baseURL)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 340)
                            .onChange(of: baseURL) { _, newValue in
                                AIExplainerConfig.baseURL = newValue
                                markCustom()
                            }
                    }
                    Divider()
                    SettingsRow(label: L10n.AIAssistant.modelLabel, help: "Model name as accepted by the provider", labelWidth: 170) {
                        TextField("model-name", text: $model)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 340)
                            .onChange(of: model) { _, newValue in
                                AIExplainerConfig.model = newValue
                                markCustom()
                            }
                    }
                    Divider()
                    SettingsRow(label: L10n.AIAssistant.apiKeyLabel, help: L10n.AIAssistant.apiKeyHelp, labelWidth: 170) {
                        HStack(spacing: 5) {
                            Group {
                                if isKeyVisible {
                                    TextField("API key", text: $apiKey)
                                } else {
                                    SecureField("API key", text: $apiKey)
                                }
                            }
                            .textFieldStyle(.roundedBorder)
                            Button {
                                isKeyVisible.toggle()
                            } label: {
                                Image(systemName: isKeyVisible ? "eye.slash" : "eye")
                            }
                            .buttonStyle(.borderless)
                            .help(isKeyVisible ? "Hide value" : "Show value")
                        }
                        .frame(width: 340)
                    }
                }
            }
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.48)
            HStack(spacing: 10) {
                DownToolbarButtonView(title: L10n.AIAssistant.saveKey, systemImage: "key", iconTint: .green) { saveKey() }
                DownToolbarButtonView(title: L10n.AIAssistant.deleteKey, systemImage: "trash", iconTint: .red) { deleteKey() }
                DownToolbarButtonView(title: L10n.AIAssistant.testConnection, systemImage: "bolt", iconTint: .blue) { testConnection() }
                    .disabled(testing || !AIExplainerConfig.hasEndpoint)
                if testing { ProgressView().controlSize(.small) }
                Spacer()
            }
            statusRow
            privacyNote
        }
        .onAppear { loadKey() }
    }

    // MARK: - Preset Tracking

    /// Manual edits to URL/model switch the preset to Custom; changes that merely
    /// reflect the applied preset defaults are ignored.
    private func markCustom() {
        guard preset != .custom else { return }
        let reflectsPreset = baseURL == preset.defaultBaseURL
            && (preset.defaultModel.isEmpty || model == preset.defaultModel)
        guard !reflectsPreset else { return }
        preset = .custom
        AIExplainerConfig.preset = .custom
    }

    // MARK: - Status Row

    private var statusRow: some View {
        HStack(spacing: 8) {
            Image(systemName: statusMessage.hasPrefix("Connection OK") || statusMessage.hasPrefix("API key") ? "checkmark.circle" : "info.circle")
                .foregroundStyle(SettingsVisualStyle.secondaryText)
                .font(.system(size: 11))
            Text(statusMessage.isEmpty ? L10n.AIAssistant.keyMissing : statusMessage)
                .font(.system(size: 11))
                .foregroundStyle(SettingsVisualStyle.secondaryText)
                .textSelection(.enabled)
        }
        .padding(.top, 4)
    }

    // MARK: - Privacy Note

    private var privacyNote: some View {
        Text(L10n.AIAssistant.privacyNote)
            .font(.system(size: 11))
            .foregroundStyle(SettingsVisualStyle.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .padding(12)
            .background(SettingsVisualStyle.cardTint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - Keychain Actions

    private func loadKey() {
        do {
            apiKey = try AIKeychainStore.loadAPIKey() ?? ""
            statusMessage = apiKey.isEmpty ? L10n.AIAssistant.keyMissing : L10n.AIAssistant.keySaved
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func saveKey() {
        do {
            try AIKeychainStore.saveAPIKey(apiKey)
            apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
            statusMessage = apiKey.isEmpty ? L10n.AIAssistant.keyDeleted : L10n.AIAssistant.keySaved
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func deleteKey() {
        do {
            try AIKeychainStore.deleteAPIKey()
            apiKey = ""
            statusMessage = L10n.AIAssistant.keyDeleted
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    // MARK: - Connection Test

    private func testConnection() {
        testing = true
        statusMessage = L10n.AIAssistant.testing
        Task {
            defer { testing = false }
            do {
                let reply = try await AIExplainer.testConnection()
                statusMessage = L10n.AIAssistant.testOK(reply)
            } catch {
                statusMessage = L10n.AIAssistant.testFailed(error.localizedDescription)
            }
        }
    }
}
