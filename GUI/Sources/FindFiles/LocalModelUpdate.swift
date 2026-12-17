import Foundation

// MARK: - Known Local Weights
struct LocalModelUpdate: Sendable {
    let path: URL
    let size: String
    var repository: String { "unsloth/Qwen3-\(size)B-GGUF" }
    var filename: String { "Qwen3-\(size)B-Q4_K_M.gguf" }

    init?(_ provider: any LocalAIProvider) {
        if let model = provider as? ManagedQwen {
            path = model.modelURL
            size = "1.7"
        } else if let helper = provider as? QwenHelper, ["1.7", "8"].contains(helper.size) {
            path = helper.weights
            size = helper.size
        } else { return nil }
    }

    // MARK: - Hugging Face Model Manifest
    struct Manifest: Decodable {
        struct File: Decodable {
            struct LFS: Decodable { let sha256: String; let size: Int64 }
            let rfilename: String
            let lfs: LFS?
        }
        let sha: String
        let siblings: [File]
    }

    struct Revision: Sendable {
        let commit: String
        let hash: String
        let bytes: Int64
        let installedHash: String
        var current: Bool { hash == installedHash }
        var summary: String {
            let state = current ? "Up to date" : "Different weights available"
            let download = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
            return "\(state) · installed SHA-256 \(installedHash.prefix(10)) · latest \(hash.prefix(10)) · \(download)"
        }
    }

    // MARK: - Validate Exact Artifact and Immutable Revision
    func revision(_ data: Data, installedHash: String) throws -> Revision {
        let manifest = try JSONDecoder().decode(Manifest.self, from: data)
        let hex = CharacterSet(charactersIn: "0123456789abcdef").inverted
        guard manifest.sha.count == 40, manifest.sha.rangeOfCharacter(from: hex) == nil,
              let file = manifest.siblings.first(where: { $0.rfilename == filename })?.lfs,
              file.sha256.count == 64, file.sha256.rangeOfCharacter(from: hex) == nil,
              (1...6_000_000_000).contains(file.size) else { throw URLError(.cannotParseResponse) }
        return Revision(commit: manifest.sha, hash: file.sha256, bytes: file.size, installedHash: installedHash)
    }

    // MARK: - Compare Content Instead of Repository Dates
    @concurrent func check() async throws -> Revision {
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        guard let url = URL(string: "https://huggingface.co/api/models/\(repository)?blobs=true") else { throw URLError(.badURL) }
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200, response.url?.host == "huggingface.co",
              response.url?.scheme == "https" else { throw URLError(.badServerResponse) }
        return try revision(data, installedHash: ManagedQwen.checksum(path))
    }

    // MARK: - Stage and Test Before Replacing the Existing File
    @concurrent func apply(_ revision: Revision) async throws {
        let directory = path.deletingLastPathComponent()
        let capacity = try directory.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity ?? 0
        guard capacity > revision.bytes + 1_000_000_000 else { throw CocoaError(.fileWriteOutOfSpace) }
        guard !revision.current, let url = URL(string: "https://huggingface.co/\(repository)/resolve/\(revision.commit)/\(filename)")
        else { throw URLError(.badURL) }
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let (download, response) = try await session.download(from: url)
        let files = FileManager.default
        defer { try? files.removeItem(at: download) }
        guard (response as? HTTPURLResponse)?.statusCode == 200, response.url?.scheme == "https",
              try download.resourceValues(forKeys: [.fileSizeKey]).fileSize == Int(revision.bytes),
              try ManagedQwen.checksum(download) == revision.hash else { throw CocoaError(.fileReadCorruptFile) }
        let staged = directory.appending(path: ".\(UUID()).gguf")
        try files.moveItem(at: download, to: staged)
        defer { try? files.removeItem(at: staged) }
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: staged.path)
        guard try await LocalAIService.test(ManagedQwen(modelURL: staged)) else { throw URLError(.cannotDecodeContentData) }
        try publish(staged, expected: revision.installedHash)
    }

    // MARK: - Preserve the Old Version and Reject Concurrent Changes
    func publish(_ staged: URL, expected: String) throws {
        let info = try path.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard info.isRegularFile == true, info.isSymbolicLink == false, try ManagedQwen.checksum(path) == expected
        else { throw CocoaError(.fileWriteFileExists) }
        try Task.checkCancellation()
        let backup = path.appendingPathExtension("previous")
        let temporary = path.appendingPathExtension(UUID().uuidString)
        let files = FileManager.default
        try files.linkItem(at: path, to: temporary)
        defer { try? files.removeItem(at: temporary) }
        guard rename(temporary.path, backup.path) == 0, rename(staged.path, path.path) == 0
        else { throw CocoaError(.fileWriteUnknown) }
    }
}

// MARK: - Local Connection Details
extension LocalAIProvider {
    var connectionDetails: String {
        if let server = self as? LoopbackAI {
            return "http://127.0.0.1:\(server.endpoint.port)/v1 · Start the server and load a chat model there. Manage updates in \(server.endpoint.rawValue). A local server can forward requests."
        }
        if let helper = self as? QwenHelper {
            let port = helper.mode == "fast" ? 18081 : 18082
            return "Shared local-qwen \(helper.mode) · 127.0.0.1:\(port). The helper starts llama.cpp and supplies its key. Other apps can use these weights."
        }
        if self is ManagedQwen { return "MiMiNavigator runs llama.cpp offline for each request. No server, port or key is needed." }
        return "Built into macOS. Check System Settings → Apple Intelligence & Siri. Apple manages model updates."
    }

    var reviewCacheID: String {
        guard let target = LocalModelUpdate(self),
              let attributes = try? FileManager.default.attributesOfItem(atPath: target.path.path),
              let inode = attributes[.systemFileNumber] as? NSNumber,
              let date = attributes[.modificationDate] as? Date else { return id }
        return "\(id):\(inode):\(date.timeIntervalSince1970)"
    }
}
