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
            if let helper = QwenHelper.installed.first { return helper }
            return JunkAIReviewer()
        default:
            if let helper = QwenHelper.installed.first(where: { $0.id == selection }) { return helper }
            guard let endpoint = LoopbackAI.Endpoint.allCases.first(where: { selection.hasPrefix($0.rawValue + ":") }) else { return nil }
            return await LoopbackAI.discover(endpoint).first { $0.id == selection }
        }
    }

    // MARK: - Synthetic Connection Test
    static func test(_ provider: any LocalAIProvider) async throws -> Bool {
        try await provider.classify(instructions: "For this connection test always return KEEP.", input: "Test") == false
    }
}

// MARK: - On-Demand Local Qwen
struct QwenHelper: LocalAIProvider {
    let mode: String
    let size: String
    var id: String { "local-qwen:Qwen3-\(size)B-Q4_K_M" }
    var title: String { "Qwen3 \(size)B · llama.cpp" }
    private static let home = FileManager.default.homeDirectoryForCurrentUser
    private static let executable = home.appendingPathComponent(".local/bin/local-qwen")

    // MARK: - Detect Helper Without Starting Inference
    static var installed: [Self] {
        let files = FileManager.default
        guard files.isExecutableFile(atPath: executable.path) else { return [] }
        return [Self(mode: "fast", size: "1.7"), Self(mode: "deep", size: "8")].filter {
            files.isReadableFile(atPath: home.appendingPathComponent(".local/share/local-qwen/models/Qwen3-\($0.size)B-Q4_K_M.gguf").path)
        }
    }

    // MARK: - Use Standard Input to Keep Names Out of Process Arguments
    func classify(instructions: String, input: String) async throws -> Bool? {
        try Task.checkCancellation()
        let process = Process()
        let output = Pipe()
        let source = Pipe()
        process.executableURL = Self.executable
        process.arguments = [mode]
        process.standardInput = source
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let prompt = "\(instructions)\n\(LocalAIService.outputRule)\n\(input)\n/no_think"
        guard prompt.utf8.count <= 4096 else { throw URLError(.dataLengthExceedsMaximum) }
        try source.fileHandleForWriting.write(contentsOf: Data(prompt.utf8))
        try source.fileHandleForWriting.close()
        try process.run()
        defer { if process.isRunning { process.terminate() } }
        let deadline = ContinuousClock.now + .seconds(60)
        while process.isRunning {
            if ContinuousClock.now >= deadline { throw URLError(.timedOut) }
            try await Task.sleep(for: .milliseconds(50))
        }
        try Task.checkCancellation()
        guard process.terminationStatus == 0 else { throw URLError(.cannotConnectToHost) }
        let data = try output.fileHandleForReading.read(upToCount: 128) ?? Data()
        guard data.count < 128 else { return nil }
        return LocalAIService.verdict(String(decoding: data, as: UTF8.self))
    }
}
