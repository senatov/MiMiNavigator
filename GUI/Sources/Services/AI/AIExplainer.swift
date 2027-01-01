// AIExplainer.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: OpenAI-compatible chat-completions client for the optional
//   AI error explainer. User-triggered only: sends the exact diagnostic text
//   shown in the alert — never file contents. Ephemeral URLSession without
//   cookies, cache, credentials or redirects, bounded response size.

import Foundation

// MARK: - AI Explainer Error

enum AIExplainerError: LocalizedError {
    case notConfigured
    case invalidEndpoint
    case httpStatus(Int, String)
    case invalidResponse
    case responseTooLarge

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            "AI explanations are not configured. Enable them in Settings → AI Assistant."
        case .invalidEndpoint:
            "The AI endpoint URL is invalid. Check Settings → AI Assistant."
        case .httpStatus(let code, let body):
            "The AI server returned HTTP \(code).\(body.isEmpty ? "" : "\n\(body)")"
        case .invalidResponse:
            "The AI server returned an unexpected response."
        case .responseTooLarge:
            "The AI server response exceeded the size limit."
        }
    }
}

// MARK: - AI Explainer

@MainActor
enum AIExplainer {
    private static let maxResponseBytes = 512 * 1024
    private static let systemPrompt = """
        You are a support assistant embedded in MiMiNavigator, a dual-panel file manager for macOS. \
        The user clicked \"Explain with AI\" on an error dialog. Explain the diagnostic below in clear \
        plain language: what happened, the most likely cause, and what the user can do next. \
        Be concise — short paragraphs or bullet points. Do not invent causes or claim certainty \
        when the diagnostic does not support it. Answer in the language of the diagnostic text.
        """

    // MARK: - Explain a Diagnostic

    /// Sends the diagnostic text to the configured endpoint and returns the explanation.
    static func explain(diagnostic: String) async throws -> String {
        guard AIExplainerConfig.isConfigured, let endpoint = AIExplainerConfig.endpointURL else {
            throw AIExplainerError.notConfigured
        }
        return try await chat(
            endpoint: endpoint,
            model: AIExplainerConfig.model.trimmingCharacters(in: .whitespacesAndNewlines),
            apiKey: try? AIKeychainStore.loadAPIKey(),
            userText: diagnostic,
            maxTokens: 800,
            temperature: 0.2
        )
    }

    // MARK: - Connection Test

    /// Minimal round-trip used by the Settings pane; returns the raw reply.
    /// Works before the feature is enabled so the pane can validate first.
    static func testConnection() async throws -> String {
        guard AIExplainerConfig.hasEndpoint, let endpoint = AIExplainerConfig.endpointURL else {
            throw AIExplainerError.notConfigured
        }
        return try await chat(
            endpoint: endpoint,
            model: AIExplainerConfig.model.trimmingCharacters(in: .whitespacesAndNewlines),
            apiKey: try? AIKeychainStore.loadAPIKey(),
            userText: "Reply with exactly: OK",
            maxTokens: 8,
            temperature: 0
        )
    }

    // MARK: - Chat Completions Round-Trip

    /// Parameterized request — internal so tests can target a loopback server
    /// without touching real preferences or Keychain.
    static func chat(endpoint: URL, model: String, apiKey: String?, userText: String,
                     maxTokens: Int, temperature: Double) async throws -> String {
        let body: [String: Any] = [
            "model": model,
            "stream": false,
            "temperature": temperature,
            "max_tokens": maxTokens,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userText],
            ],
        ]
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let apiKey, !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        let data = try await send(request)
        return try parseContent(from: data)
    }

    // MARK: - Bound Transport

    private static func send(_ request: URLRequest) async throws -> Data {
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [:]
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 120
        let session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw AIExplainerError.invalidResponse }
        var data = Data()
        for try await byte in bytes {
            guard data.count < maxResponseBytes else { throw AIExplainerError.responseTooLarge }
            data.append(byte)
        }
        guard http.statusCode == 200 else {
            let snippet = String(decoding: data.prefix(300), as: UTF8.self)
            throw AIExplainerError.httpStatus(http.statusCode, snippet)
        }
        return data
    }

    // MARK: - Response Parsing

    static func parseContent(from data: Data) throws -> String {
        struct Message: Decodable { let content: String? }
        struct Choice: Decodable { let message: Message }
        struct Response: Decodable { let choices: [Choice] }
        let decoded = try JSONDecoder().decode(Response.self, from: data)
        guard let content = decoded.choices.first?.message.content?.trimmingCharacters(in: .whitespacesAndNewlines),
              !content.isEmpty else { throw AIExplainerError.invalidResponse }
        return content
    }

    // MARK: - Reject Redirects

    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }
}
