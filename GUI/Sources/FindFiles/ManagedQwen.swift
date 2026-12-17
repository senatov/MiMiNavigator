import AppKit
import CryptoKit

// MARK: - Private, One-Shot Qwen Runtime
struct ManagedQwen: LocalAIProvider {
    var modelURL = Self.weights
    let id = "managed:Qwen3-1.7B-Q4_K_M"
    let title = "Qwen3 1.7B · MiMiNavigator"
    static let executable = URL(filePath: "/opt/homebrew/bin/llama-completion")
    static let brew = URL(filePath: "/opt/homebrew/bin/brew")
    static let fileName = "Qwen3-1.7B-Q4_K_M.gguf"
    static let folder = URL.applicationSupportDirectory.appending(path: "MiMiNavigator/Models")
    static let weights = folder.appending(path: fileName)
    static let digest = "b139949c5bd74937ad8ed8c8cf3d9ffb1e99c866c823204dc42c0d91fa181897"
    static var installed: Bool {
        FileManager.default.isExecutableFile(atPath: executable.path) && FileManager.default.isReadableFile(atPath: weights.path)
    }

    // MARK: - Offline Inference
    func classify(instructions: String, input: String) async throws -> Bool? {
        let prompt = "<|im_start|>system\n\(instructions)\n\(LocalAIService.outputRule)<|im_end|>\n<|im_start|>user\n\(input) /no_think<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n"
        let arguments = ["--offline", "-m", modelURL.path, "-c", "2048", "-n", "12", "--temp", "0",
                         "--no-display-prompt", "-no-cnv", "-f", "/dev/stdin", "--grammar", #"root ::= "KEEP" | "REVIEW""#]
        let response = try await LocalProcess.run(Self.executable, arguments, prompt)
        return LocalAIService.verdict(response.replacingOccurrences(of: #" \[end of text\]\s*$"#, with: "", options: .regularExpression))
    }

    // MARK: - Verify the Download Before Publishing the Model
    @concurrent static func install() async throws {
        let files = FileManager.default
        guard !files.fileExists(atPath: weights.path) else { throw CocoaError(.fileWriteFileExists) }
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        if !files.isExecutableFile(atPath: executable.path) {
            _ = try await LocalProcess.run(brew, ["install", "llama.cpp"], "", installer: true)
        }
        try Task.checkCancellation()
        guard files.isExecutableFile(atPath: executable.path),
              let url = URL(string: "https://huggingface.co/unsloth/Qwen3-1.7B-GGUF/resolve/d7f544eead698dbd1f15126ef60b45a1e1933222/" + fileName)
        else { throw CocoaError(.fileNoSuchFile) }
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let (temp, response) = try await session.download(from: url)
        defer { try? files.removeItem(at: temp) }
        guard (response as? HTTPURLResponse)?.statusCode == 200, response.url?.scheme == "https",
              try checksum(temp) == digest else { throw CocoaError(.fileReadCorruptFile) }
        try Task.checkCancellation()
        try files.moveItem(at: temp, to: weights)
    }

    // MARK: - Stream SHA-256
    static func checksum(_ url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        while let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty {
            try Task.checkCancellation()
            hash.update(data: chunk)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - Owned Local Process
enum LocalProcess {
    @concurrent static func run(_ executable: URL, _ args: [String], _ prompt: String, installer: Bool = false) async throws -> String {
        try Task.checkCancellation()
        let process = Process()
        let output = Pipe()
        let source = Pipe()
        process.executableURL = executable
        process.arguments = args
        process.standardInput = source
        process.standardError = FileHandle.nullDevice
        if installer {
            process.standardOutput = FileHandle.nullDevice
            process.environment = ["HOME": NSHomeDirectory(), "PATH": "/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin",
                                   "HOMEBREW_NO_AUTO_UPDATE": "1", "HOMEBREW_NO_INSTALL_CLEANUP": "1", "NONINTERACTIVE": "1"]
        } else {
            process.standardOutput = output
        }
        guard prompt.utf8.count <= 4096 else { throw URLError(.dataLengthExceedsMaximum) }
        try source.fileHandleForWriting.write(contentsOf: Data(prompt.utf8))
        try source.fileHandleForWriting.close()
        try process.run()
        defer { if process.isRunning { process.terminate() } }
        let deadline = ContinuousClock.now + .seconds(installer ? 900 : 60)
        while process.isRunning {
            if ContinuousClock.now >= deadline { throw URLError(.timedOut) }
            try await Task.sleep(for: .milliseconds(100))
        }
        try Task.checkCancellation()
        guard process.terminationStatus == 0 else { throw URLError(.cannotConnectToHost) }
        if installer { return "" }
        let data = try output.fileHandleForReading.read(upToCount: 128) ?? Data()
        guard data.count < 128 else { throw URLError(.dataLengthExceedsMaximum) }
        return String(decoding: data, as: UTF8.self)
    }
}
