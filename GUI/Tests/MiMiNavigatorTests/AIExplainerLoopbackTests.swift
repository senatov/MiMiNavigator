// AIExplainerLoopbackTests.swift
// MiMiNavigatorTests
//
// Description: End-to-end tests of the AI explainer HTTP layer against a real
//   loopback NWListener server — request shape, auth header, response parsing
//   and HTTP error mapping. No external processes, no real preferences.

import Foundation
import Network
import XCTest
@testable import MiMiNavigator

// MARK: - AI Explainer Loopback Tests

@MainActor
final class AIExplainerLoopbackTests: XCTestCase {

    func testChatRoundTripSendsExpectedRequest() async throws {
        let server = LoopbackChatServer(responseBody: #"{"choices":[{"message":{"content":"OK"}}]}"#)
        try server.start()
        defer { server.stop() }
        let endpoint = try XCTUnwrap(URL(string: "http://127.0.0.1:\(server.port)/v1/chat/completions"))

        let reply = try await AIExplainer.chat(
            endpoint: endpoint, model: "test-model", apiKey: "secret-key",
            userText: "Hello", maxTokens: 8, temperature: 0)

        XCTAssertEqual(reply, "OK")
        let request = server.lastRequest
        XCTAssertTrue(request.hasPrefix("POST /v1/chat/completions"), "Unexpected request line: \(request.prefix(80))")
        XCTAssertTrue(request.contains("Authorization: Bearer secret-key"), "Missing auth header")
        XCTAssertTrue(request.contains("test-model"), "Missing model in body")
        XCTAssertTrue(request.contains("Hello"), "Missing user text in body")
    }

    func testChatOmitsAuthHeaderWithoutKey() async throws {
        let server = LoopbackChatServer(responseBody: #"{"choices":[{"message":{"content":"OK"}}]}"#)
        try server.start()
        defer { server.stop() }
        let endpoint = try XCTUnwrap(URL(string: "http://127.0.0.1:\(server.port)/v1/chat/completions"))

        _ = try await AIExplainer.chat(
            endpoint: endpoint, model: "m", apiKey: nil, userText: "Hi", maxTokens: 8, temperature: 0)

        XCTAssertFalse(server.lastRequest.contains("Authorization"), "Auth header must be absent without a key")
    }

    func testChatMapsHTTPErrorWithBodySnippet() async throws {
        let server = LoopbackChatServer(statusCode: 500, responseBody: "boom")
        try server.start()
        defer { server.stop() }
        let endpoint = try XCTUnwrap(URL(string: "http://127.0.0.1:\(server.port)/v1/chat/completions"))

        do {
            _ = try await AIExplainer.chat(
                endpoint: endpoint, model: "m", apiKey: nil, userText: "Hi", maxTokens: 8, temperature: 0)
            XCTFail("Expected httpStatus error")
        } catch let AIExplainerError.httpStatus(code, snippet) {
            XCTAssertEqual(code, 500)
            XCTAssertEqual(snippet, "boom")
        }
    }
}

// MARK: - Loopback Chat Server

/// Minimal HTTP/1.1 server: captures one POST request, replies with a canned response.
private final class LoopbackChatServer: @unchecked Sendable {
    private let statusCode: Int
    private let responseBody: String
    private var listener: NWListener?
    private let lock = NSLock()
    private var capturedRequest = ""
    private(set) var port: UInt16 = 0

    var lastRequest: String {
        lock.lock()
        defer { lock.unlock() }
        return capturedRequest
    }

    init(statusCode: Int = 200, responseBody: String) {
        self.statusCode = statusCode
        self.responseBody = responseBody
    }

    // MARK: - Start

    func start() throws {
        let parameters = NWParameters.tcp
        parameters.requiredInterfaceType = .loopback
        let listener = try NWListener(using: parameters, on: 0)
        self.listener = listener
        listener.newConnectionHandler = { [weak self] connection in
            self?.handle(connection)
        }
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { (state: NWListener.State) in
            if case .ready = state { ready.signal() }
        }
        listener.start(queue: .global())
        guard ready.wait(timeout: .now() + 5) == .success, let assigned = listener.port else {
            throw CocoaError(.fileReadUnknown)
        }
        port = assigned.rawValue
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    // MARK: - Connection Handling

    private func handle(_ connection: NWConnection) {
        connection.start(queue: .global())
        receive(Data(), connection: connection)
    }

    /// Accumulates until headers plus the Content-Length body are complete.
    /// Data passes by value so the @Sendable completion captures no inout state.
    private func receive(_ received: Data, connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] content, _, isComplete, error in
            guard let self else { return }
            var data = received
            if let content { data.append(content) }
            if self.tryRespond(data, connection: connection) { return }
            if error != nil || isComplete {
                connection.cancel()
                return
            }
            self.receive(data, connection: connection)
        }
    }

    /// Responds once the full request arrived; returns false when incomplete.
    private func tryRespond(_ received: Data, connection: NWConnection) -> Bool {
        guard let headerEnd = received.range(of: Data("\r\n\r\n".utf8)) else { return false }
        let head = String(decoding: received[..<headerEnd.lowerBound], as: UTF8.self)
        var contentLength = 0
        for line in head.components(separatedBy: "\r\n") where line.lowercased().hasPrefix("content-length:") {
            let value = String(line.dropFirst("content-length:".count)).trimmingCharacters(in: .whitespaces)
            contentLength = Int(value) ?? 0
        }
        let bodyStart = headerEnd.upperBound
        guard received.count - bodyStart >= contentLength else { return false }
        lock.lock()
        capturedRequest = String(decoding: received, as: UTF8.self)
        lock.unlock()
        let body = Data(responseBody.utf8)
        let statusLine = "HTTP/1.1 \(statusCode) \(statusCode == 200 ? "OK" : "Error")\r\n"
        let responseHead = statusLine + "Content-Type: application/json\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(responseHead.utf8) + body, completion: .contentProcessed { _ in
            connection.cancel()
        })
        return true
    }
}
