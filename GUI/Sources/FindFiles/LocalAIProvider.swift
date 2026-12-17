import Foundation

// MARK: - Local AI Provider
protocol LocalAIProvider: Sendable {
    var id: String { get }
    var title: String { get }
    func classify(instructions: String, input: String) async throws -> Bool?
}

// MARK: - Local AI Discovery
enum LocalAIService {
    static let preference = "cleanup.localAI.provider"
    static let automatic = "automatic"
    static let disabled = "disabled"
    static let outputRule = "Return exactly one word, KEEP or REVIEW. No explanation."

    // MARK: - Read Provider Selection
    @MainActor static var selection: String {
        get { MiMiDefaults.shared.string(forKey: preference) ?? "apple" }
        set { MiMiDefaults.shared.set(newValue, forKey: preference) }
    }

    // MARK: - Parse Restricted Output
    static func verdict(_ text: String) -> Bool? {
        switch text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "KEEP": false
        case "REVIEW": true
        default: nil
        }
    }

    // MARK: - Discover Installed Helpers and Running Servers
    static func discover() async -> [any LocalAIProvider] {
        var providers: [any LocalAIProvider] = [JunkAIReviewer()]
        if ManagedQwen.installed { providers.append(ManagedQwen()) }
        providers.append(contentsOf: QwenHelper.installed)
        for endpoint in LoopbackAI.Endpoint.allCases {
            if Task.isCancelled { break }
            providers.append(contentsOf: await LoopbackAI.discover(endpoint))
        }
        return providers
    }

    // MARK: - Resolve Only the Selected Backend
    static func resolve(_ selection: String) async throws -> (any LocalAIProvider)? {
        switch selection {
        case disabled: return nil
        case "apple": return JunkAIReviewer()
        case automatic:
            if JunkAIReviewer.isAvailable { return JunkAIReviewer() }
            if ManagedQwen.installed { return ManagedQwen() }
            if let helper = QwenHelper.installed.first { return helper }
            return JunkAIReviewer()
        case ManagedQwen().id: return ManagedQwen.installed ? ManagedQwen() : nil
        default:
            if let helper = QwenHelper.installed.first(where: { $0.id == selection }) { return helper }
            guard let endpoint = LoopbackAI.Endpoint.allCases.first(where: { selection.hasPrefix($0.rawValue + ":") }) else { return nil }
            return await LoopbackAI.discover(endpoint).first { $0.id == selection }
        }
    }

    // MARK: - Synthetic Connection Test
    static func test(_ provider: any LocalAIProvider) async throws -> Bool {
        try await AIWorkload.classify(provider, instructions: "For this connection test always return KEEP.", input: "Test", background: false) == false
    }
}

// MARK: - On-Demand Local Qwen
struct QwenHelper: LocalAIProvider {
    let mode: String
    let size: String
    var id: String { "local-qwen:Qwen3-\(size)B-Q4_K_M" }
    var title: String { "Qwen3 \(size)B · llama.cpp" }
    private static let home = FileManager.default.homeDirectoryForCurrentUser
    var weights: URL { Self.home.appendingPathComponent(".local/share/local-qwen/models/Qwen3-\(size)B-Q4_K_M.gguf") }
    private static let executable = home.appendingPathComponent(".local/bin/local-qwen")

    // MARK: - Detect Helper Without Starting Inference
    static var installed: [Self] {
        let files = FileManager.default
        guard files.isExecutableFile(atPath: executable.path) else { return [] }
        return [Self(mode: "fast", size: "1.7"), Self(mode: "deep", size: "8")].filter {
            files.isReadableFile(atPath: $0.weights.path)
        }
    }

    // MARK: - Use Standard Input to Keep Names Out of Process Arguments
    func classify(instructions: String, input: String) async throws -> Bool? {
        let prompt = "\(instructions)\n\(LocalAIService.outputRule)\n\(input)\n/no_think"
        let output = try await LocalProcess.run(Self.executable, [mode], prompt)
        return LocalAIService.verdict(output)
    }
}
