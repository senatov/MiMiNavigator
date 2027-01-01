// AIExplainerConfig.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: User configuration for the optional AI error explainer.
//   OpenAI-compatible endpoint (base URL + model) persisted in MiMiDefaults;
//   the API key lives in Keychain (see AIKeychainStore). All state is @MainActor.

import Foundation

// MARK: - AI Provider Preset

/// Known OpenAI-compatible providers; presets only prefill URL and model.
enum AIProviderPreset: String, CaseIterable, Identifiable {
    case mistral
    case openAI
    case openRouter
    case ollama
    case lmStudio
    case llamaCpp
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mistral: "Mistral AI"
        case .openAI: "OpenAI"
        case .openRouter: "OpenRouter"
        case .ollama: "Ollama (local)"
        case .lmStudio: "LM Studio (local)"
        case .llamaCpp: "llama.cpp server (local)"
        case .custom: "Custom"
        }
    }

    var defaultBaseURL: String {
        switch self {
        case .mistral: "https://api.mistral.ai/v1"
        case .openAI: "https://api.openai.com/v1"
        case .openRouter: "https://openrouter.ai/api/v1"
        case .ollama: "http://127.0.0.1:11434/v1"
        case .lmStudio: "http://127.0.0.1:1234/v1"
        case .llamaCpp: "http://127.0.0.1:8080/v1"
        case .custom: ""
        }
    }

    var defaultModel: String {
        switch self {
        case .mistral: "mistral-small-latest"
        case .openAI: "gpt-4o-mini"
        case .openRouter: ""
        case .ollama: ""
        case .lmStudio: ""
        case .llamaCpp: ""
        case .custom: ""
        }
    }

    /// Local loopback endpoints need no API key.
    var isLocal: Bool {
        switch self {
        case .ollama, .lmStudio, .llamaCpp: true
        default: false
        }
    }
}

// MARK: - AI Explainer Config

@MainActor
enum AIExplainerConfig {
    private static let enabledKey = "aiExplain.enabled"
    private static let presetKey = "aiExplain.preset"
    private static let baseURLKey = "aiExplain.baseURL"
    private static let modelKey = "aiExplain.model"

    // MARK: - Persisted State

    static var enabled: Bool {
        get { MiMiDefaults.shared.bool(forKey: enabledKey) }
        set { MiMiDefaults.shared.set(newValue, forKey: enabledKey) }
    }

    static var preset: AIProviderPreset {
        get {
            guard let raw = MiMiDefaults.shared.string(forKey: presetKey) else { return .custom }
            return AIProviderPreset(rawValue: raw) ?? .custom
        }
        set { MiMiDefaults.shared.set(newValue.rawValue, forKey: presetKey) }
    }

    static var baseURL: String {
        get { MiMiDefaults.shared.string(forKey: baseURLKey) ?? "" }
        set { MiMiDefaults.shared.set(newValue, forKey: baseURLKey) }
    }

    static var model: String {
        get { MiMiDefaults.shared.string(forKey: modelKey) ?? "" }
        set { MiMiDefaults.shared.set(newValue, forKey: modelKey) }
    }

    // MARK: - Validation

    /// Normalized chat-completions endpoint, or nil when the URL is unusable.
    static var endpointURL: URL? {
        normalizedEndpoint(baseURL: baseURL)
    }

    /// Pure normalization: adds /chat/completions unless already present,
    /// strips trailing slashes, accepts only http/https. Testable without defaults.
    static func normalizedEndpoint(baseURL: String) -> URL? {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var components = URLComponents(string: trimmed) else { return nil }
        guard components.scheme == "https" || components.scheme == "http" else { return nil }
        var path = components.path
        while path.hasSuffix("/") { path.removeLast() }
        if !path.hasSuffix("/chat/completions") { path += "/chat/completions" }
        components.path = path
        return components.url
    }

    /// Endpoint and model are usable (independent of the enable toggle).
    static var hasEndpoint: Bool {
        endpointURL != nil && !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The explainer is usable when enabled with a valid endpoint and model.
    static var isConfigured: Bool {
        enabled && hasEndpoint
    }

    // MARK: - Apply Preset

    static func apply(preset: AIProviderPreset) {
        self.preset = preset
        guard preset != .custom else { return }
        baseURL = preset.defaultBaseURL
        if !preset.defaultModel.isEmpty { model = preset.defaultModel }
    }
}
