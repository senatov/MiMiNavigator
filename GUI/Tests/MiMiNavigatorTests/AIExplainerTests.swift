// AIExplainerTests.swift
// MiMiNavigatorTests
//
// Description: Pure-logic tests for the AI error explainer — endpoint
//   normalization, provider presets and response parsing. Deliberately avoid
//   MiMiDefaults and Keychain so tests never touch real user preferences.

import Foundation
import XCTest
@testable import MiMiNavigator

// MARK: - AI Explainer Tests

@MainActor
final class AIExplainerTests: XCTestCase {

    // MARK: - Endpoint Normalization

    func testEndpointAppendsChatCompletions() {
        let url = AIExplainerConfig.normalizedEndpoint(baseURL: "https://api.mistral.ai/v1")
        XCTAssertEqual(url?.absoluteString, "https://api.mistral.ai/v1/chat/completions")
    }

    func testEndpointKeepsExistingChatCompletionsSuffix() {
        let url = AIExplainerConfig.normalizedEndpoint(baseURL: "http://127.0.0.1:11434/v1/chat/completions")
        XCTAssertEqual(url?.absoluteString, "http://127.0.0.1:11434/v1/chat/completions")
    }

    func testEndpointStripsTrailingSlashes() {
        let url = AIExplainerConfig.normalizedEndpoint(baseURL: "http://127.0.0.1:8080/v1/")
        XCTAssertEqual(url?.absoluteString, "http://127.0.0.1:8080/v1/chat/completions")
    }

    func testEndpointRejectsEmptyAndNonHTTP() {
        XCTAssertNil(AIExplainerConfig.normalizedEndpoint(baseURL: ""))
        XCTAssertNil(AIExplainerConfig.normalizedEndpoint(baseURL: "   "))
        XCTAssertNil(AIExplainerConfig.normalizedEndpoint(baseURL: "ftp://example.com/v1"))
    }

    // MARK: - Provider Presets

    func testPresetsFillDefaults() {
        XCTAssertEqual(AIProviderPreset.mistral.defaultBaseURL, "https://api.mistral.ai/v1")
        XCTAssertFalse(AIProviderPreset.mistral.defaultModel.isEmpty)
        XCTAssertEqual(AIProviderPreset.ollama.defaultBaseURL, "http://127.0.0.1:11434/v1")
        XCTAssertTrue(AIProviderPreset.ollama.isLocal)
        XCTAssertTrue(AIProviderPreset.lmStudio.isLocal)
        XCTAssertTrue(AIProviderPreset.llamaCpp.isLocal)
        XCTAssertFalse(AIProviderPreset.mistral.isLocal)
        XCTAssertFalse(AIProviderPreset.openAI.isLocal)
        XCTAssertFalse(AIProviderPreset.openRouter.isLocal)
    }

    // MARK: - Response Parsing

    func testParseContentReadsFirstChoice() throws {
        let json = #"{"choices":[{"message":{"content":"  The archive is truncated.  "}}]}"#
        let text = try AIExplainer.parseContent(from: Data(json.utf8))
        XCTAssertEqual(text, "The archive is truncated.")
    }

    func testParseContentRejectsEmptyChoices() {
        let json = #"{"choices":[]}"#
        XCTAssertThrowsError(try AIExplainer.parseContent(from: Data(json.utf8))) {
            guard case AIExplainerError.invalidResponse = $0 else {
                return XCTFail("Unexpected error: \($0)")
            }
        }
    }

    func testParseContentRejectsBlankContent() {
        let json = #"{"choices":[{"message":{"content":"   "}}]}"#
        XCTAssertThrowsError(try AIExplainer.parseContent(from: Data(json.utf8)))
    }

    func testParseContentRejectsMalformedJSON() {
        XCTAssertThrowsError(try AIExplainer.parseContent(from: Data("not json".utf8)))
    }
}
