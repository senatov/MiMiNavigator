import Foundation

// MARK: - Local OpenAI-Compatible Server
struct LoopbackAI: LocalAIProvider {
    // MARK: - Fixed Loopback Endpoints
    enum Endpoint: String, CaseIterable {
        case llama = "llama.cpp"
        case ollama = "Ollama"
        case studio = "LM Studio"

        var port: Int {
            switch self {
            case .llama: 8080
            case .ollama: 11434
            case .studio: 1234
            }
        }
    }

    let endpoint: Endpoint
    let model: String
    var id: String { "\(endpoint.rawValue):\(model)" }
    var title: String { "\(endpoint.rawValue) · \(model)" }

    // MARK: - Discover Chat Candidates
    static func discover(_ endpoint: Endpoint) async -> [Self] {
        do {
            let data = try await request(endpoint, body: nil)
            return try models(in: data).map { Self(endpoint: endpoint, model: $0) }
        } catch {
            return []
        }
    }

    // MARK: - Validate Advertised Model Names
    static func models(in data: Data) throws -> [String] {
        struct Model: Decodable { let id: String }
        struct Listing: Decodable { let data: [Model] }
        let ids = try JSONDecoder().decode(Listing.self, from: data).data.map(\.id)
        return Set(ids.filter {
            !$0.isEmpty && $0.utf8.count <= 200 && !$0.localizedCaseInsensitiveContains("embed")
                && !$0.lowercased().hasSuffix(":cloud") && $0.rangeOfCharacter(from: .controlCharacters) == nil
        }).sorted()
    }

    // MARK: - Constrained Classification
    func classify(instructions: String, input: String) async throws -> Bool? {
        struct Message: Decodable { let content: String }
        struct Choice: Decodable { let message: Message; let finish_reason: String }
        struct Response: Decodable { let choices: [Choice] }
        let body = try JSONSerialization.data(withJSONObject: [
            "model": model, "stream": false, "temperature": 0, "max_tokens": 32,
            "messages": [
                ["role": "system", "content": instructions + "\n" + LocalAIService.outputRule],
                ["role": "user", "content": input + "\n/no_think"]
            ]
        ])
        let data = try await Self.request(endpoint, body: body)
        let response = try JSONDecoder().decode(Response.self, from: data)
        guard response.choices.count == 1, let choice = response.choices.first, choice.finish_reason == "stop" else { return nil }
        return LocalAIService.verdict(choice.message.content)
    }

    // MARK: - Bound Transport to Localhost
    private static func request(_ endpoint: Endpoint, body: Data?) async throws -> Data {
        let path = body == nil ? "models" : "chat/completions"
        guard let url = URL(string: "http://127.0.0.1:\(endpoint.port)/v1/\(path)") else { throw URLError(.badURL) }
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [:]
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForResource = body == nil ? 2 : 60
        let session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url)
        if let body {
            request.httpMethod = "POST"
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (bytes, response) = try await session.bytes(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        var data = Data()
        for try await byte in bytes {
            guard data.count < 262144 else { throw URLError(.dataLengthExceedsMaximum) }
            data.append(byte)
        }
        return data
    }

    // MARK: - Reject Redirects
    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }
}
