// S3FileProvider.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.

import FileModelKit
import Foundation
import Synchronization

// MARK: - S3FileProvider
final class S3FileProvider: RemoteFileProvider, Sendable {
    private struct Connection: Sendable {
        let endpoint: URLComponents
        let bucket: String
        let root: [String]
        let mountPath: String
        let accessKey: String
        let secretKey: String
    }

    // MARK: - S3 failures
    enum Failure: LocalizedError {
        case configuration, pagination, unsupportedLocalItem, sizeLimit, copyOnly, objectExists
        case response(Int, region: String?)

        var errorDescription: String? {
            switch self {
                case .configuration: "Enter an S3 endpoint, signing region, bucket path, access key ID and secret access key."
                case .pagination: "S3 repeated a continuation token while listing objects."
                case .unsupportedLocalItem: "Only regular files and directories can be uploaded to S3."
                case .sizeLimit: "This S3 upload supports individual files up to 5 GB."
                case .copyOnly: "S3 supports browsing and copying. Use Copy for this transfer."
                case .objectExists: "An object already exists at the S3 destination."
                case let .response(code, region):
                    region.map { "S3 returned HTTP \(code). The bucket region reported by the endpoint is \($0)." }
                        ?? "S3 returned HTTP \(code). Check the endpoint, region, credentials and bucket permissions."
            }
        }
    }

    private let profileID: UUID
    private let region: String
    private let state = Mutex<Connection?>(nil)
    private let session: URLSession

    // MARK: - Block redirects for signed requests
    private final class RedirectBlocker: NSObject, URLSessionTaskDelegate {
        // MARK: - Decline redirected requests
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    // MARK: - Initialize a profile session
    init(profileID: UUID, region: String, configuration: URLSessionConfiguration = .ephemeral) {
        self.profileID = profileID
        self.region = region
        let options = configuration
        options.httpShouldSetCookies = false
        options.timeoutIntervalForRequest = 60
        session = URLSession(configuration: options, delegate: RedirectBlocker(), delegateQueue: nil)
    }

    var isConnected: Bool { state.withLock { $0 != nil } }
    var mountPath: String { state.withLock { $0?.mountPath ?? "" } }

    // MARK: - Verify bucket and configured prefix
    @concurrent
    func connect(host: String, port: Int, user: String, password: String, remotePath: String) async throws {
        let parts = try Self.pathParts(remotePath)
        guard let bucket = parts.first, bucket.range(of: "^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", options: .regularExpression) != nil,
              !host.isEmpty, (1...65535).contains(port),
              region.range(of: "^[a-z0-9][a-z0-9-]*$", options: .regularExpression) != nil,
              user.range(of: "^[A-Za-z0-9_-]+$", options: .regularExpression) != nil, !password.isEmpty else {
            throw Failure.configuration
        }
        var endpoint = URLComponents()
        endpoint.scheme = "https"
        endpoint.host = host
        endpoint.port = port == 443 ? nil : port
        var virtualURL = endpoint
        virtualURL.scheme = RemoteProtocol.s3.urlScheme
        virtualURL.user = profileID.uuidString
        virtualURL.path = "/" + parts.joined(separator: "/")
        guard let mount = virtualURL.url else { throw Failure.configuration }
        let connection = Connection(endpoint: endpoint, bucket: bucket, root: parts, mountPath: mount.absoluteString,
                                    accessKey: user, secretKey: password)
        _ = try await page(prefix: Self.prefix(for: parts), limit: 1, connection: connection)
        try Task.checkCancellation()
        state.withLock { $0 = connection }
    }

    // MARK: - Disconnect and cancel pending requests
    @concurrent
    func disconnect() async {
        state.withLock { $0 = nil }
        session.invalidateAndCancel()
    }

    // MARK: - List all pages under a delimiter-separated prefix
    @concurrent
    func listDirectory(_ path: String) async throws -> [RemoteFileItem] {
        let connection = try requireConnection()
        let parts = try Self.scopedParts(path, connection: connection)
        let prefix = Self.prefix(for: parts)
        var items: [Data: RemoteFileItem] = [:]
        var continuation: String?
        var seenTokens = Set<String>()
        repeat {
            try Task.checkCancellation()
            let result = try await page(prefix: prefix, continuation: continuation, connection: connection)
            for item in result.files {
                let key = Data(item.path.utf8)
                if item.isDirectory || items[key] == nil { items[key] = item }
            }
            continuation = result.next
            if let continuation, !seenTokens.insert(continuation).inserted { throw Failure.pagination }
        } while continuation != nil
        return Array(items.values)
    }

    // MARK: - Download to a unique temporary location
    @concurrent
    func downloadFile(remotePath: String) async throws -> URL {
        let connection = try requireConnection()
        let parts = try Self.objectParts(remotePath, connection: connection)
        let temporary = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: false)
        let destination = temporary.appending(path: parts[parts.count - 1])
        do {
            try await downloadToLocal(remotePath: remotePath, localPath: destination.path, recursive: false)
            return destination
        } catch {
            do {
                try FileManager.default.removeItem(at: temporary)
            } catch {
                log.warning("[S3] failed to cleanup temp directory '\(temporary.path)': \(error.localizedDescription)")
            }
            throw error
        }
    }

    // MARK: - Copy an object or prefix to disk
    @concurrent
    func downloadToLocal(remotePath: String, localPath: String, recursive: Bool) async throws {
        let destination = URL(fileURLWithPath: localPath)
        let files = FileManager.default
        if recursive {
            try await downloadPrefix(remotePath, to: destination)
            return
        }
        let connection = try requireConnection()
        let parts = try Self.objectParts(remotePath, connection: connection)
        let request = try signedRequest("GET", path: "/" + parts.joined(separator: "/"), connection: connection)
        let (temporary, response) = try await session.download(for: request)
        defer { try? files.removeItem(at: temporary) }
        try Self.validate(response, status: 200)
        try Task.checkCancellation()
        try files.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try files.moveItem(at: temporary, to: destination)
    }

    // MARK: - Stage a prefix download before publishing the local directory
    private func downloadPrefix(_ remotePath: String, to destination: URL) async throws {
        let files = FileManager.default
        let parent = destination.deletingLastPathComponent()
        try files.createDirectory(at: parent, withIntermediateDirectories: true)
        let staging = parent.appending(path: ".mimi-s3-" + UUID().uuidString, directoryHint: .isDirectory)
        try files.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: staging) }
        for child in try await listDirectory(remotePath) {
            try Task.checkCancellation()
            let local = staging.appending(path: child.name)
            guard !files.fileExists(atPath: local.path) else { throw CocoaError(.fileWriteFileExists) }
            try await downloadToLocal(remotePath: child.path, localPath: local.path, recursive: child.isDirectory)
        }
        try Task.checkCancellation()
        try files.moveItem(at: staging, to: destination)
    }

    // MARK: - Upload files without replacing existing objects
    @concurrent
    func uploadToRemote(localPath: String, remotePath: String, recursive: Bool) async throws {
        let connection = try requireConnection()
        let parts = try Self.objectParts(remotePath, connection: connection)
        let file = URL(fileURLWithPath: localPath)
        let metadata = try file.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey])
        guard metadata.isSymbolicLink != true else { throw Failure.unsupportedLocalItem }
        if recursive, metadata.isDirectory == true {
            for child in try FileManager.default.contentsOfDirectory(at: file, includingPropertiesForKeys: [.isDirectoryKey]) {
                try Task.checkCancellation()
                let directory = try child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
                try await uploadToRemote(localPath: child.path, remotePath: "/" + parts.joined(separator: "/") + "/" + child.lastPathComponent,
                                         recursive: directory)
            }
            return
        }
        guard metadata.isRegularFile == true, let size = metadata.fileSize else { throw Failure.unsupportedLocalItem }
        guard size <= 5_000_000_000 else { throw Failure.sizeLimit }
        let request = try signedRequest("PUT", path: "/" + parts.joined(separator: "/"), connection: connection,
                                        payloadHash: S3RequestSigner.fileDigest(file), headers: ["if-none-match": "*"])
        let (_, response) = try await session.upload(for: request, fromFile: file)
        try Self.validate(response, status: 200)
    }

    @concurrent func createFile(at remotePath: String) async throws { throw Failure.copyOnly }
    @concurrent func createDirectory(at remotePath: String) async throws { throw Failure.copyOnly }
    @concurrent func deleteItem(at remotePath: String, recursive: Bool) async throws { throw Failure.copyOnly }

    // MARK: - Validate a panel name
    static func isRepresentableName(_ name: String) -> Bool {
        !name.isEmpty && name != "." && name != ".." && !name.utf8.contains(47)
            && !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
    }

    // MARK: - Parse without silently collapsing empty key components
    private static func pathParts(_ path: String) throws -> [String] {
        var relative = path[...]
        if relative.first == "/" { relative.removeFirst() }
        if relative.last == "/" { relative.removeLast() }
        let parts = String(relative).components(separatedBy: "/")
        guard !parts.isEmpty, parts.allSatisfy(isRepresentableName) else { throw Failure.configuration }
        return parts
    }

    // MARK: - Restrict requests to the configured collection
    private static func scopedParts(_ path: String, connection: Connection) throws -> [String] {
        let parts = try pathParts(path)
        guard parts.count >= connection.root.count,
              zip(parts, connection.root).allSatisfy({ $0.0.utf8.elementsEqual($0.1.utf8) }) else {
            throw RemoteProviderError.invalidURL
        }
        return parts
    }

    // MARK: - Require an object beneath the profile root
    private static func objectParts(_ path: String, connection: Connection) throws -> [String] {
        let parts = try scopedParts(path, connection: connection)
        guard parts.count > connection.root.count else { throw RemoteProviderError.invalidURL }
        return parts
    }

    // MARK: - Build a listing prefix
    private static func prefix(for parts: [String]) -> String {
        parts.count > 1 ? parts.dropFirst().joined(separator: "/") + "/" : ""
    }

    // MARK: - Read the live session
    private func requireConnection() throws -> Connection {
        guard let connection = state.withLock({ $0 }) else { throw RemoteProviderError.notConnected }
        return connection
    }

    // MARK: - Fetch one listing page
    private func page(prefix: String, continuation: String? = nil, limit: Int? = nil, connection: Connection) async throws
        -> (files: [RemoteFileItem], next: String?) {
        var query = [URLQueryItem(name: "list-type", value: "2"), URLQueryItem(name: "delimiter", value: "/"),
                     URLQueryItem(name: "prefix", value: prefix), URLQueryItem(name: "encoding-type", value: "url")]
        if let continuation { query.append(URLQueryItem(name: "continuation-token", value: continuation)) }
        if let limit { query.append(URLQueryItem(name: "max-keys", value: String(limit))) }
        let request = try signedRequest("GET", path: "/" + connection.bucket, query: query, connection: connection)
        let (data, response) = try await session.data(for: request)
        try Self.validate(response, status: 200)
        return try S3Listing(bucket: connection.bucket, prefix: prefix).parse(data)
    }

    // MARK: - Sign a request with the current profile
    private func signedRequest(
        _ method: String, path: String, query: [URLQueryItem] = [], connection: Connection,
        payloadHash: String = "UNSIGNED-PAYLOAD", headers: [String: String] = [:]
    ) throws -> URLRequest {
        try S3RequestSigner.request(method: method, endpoint: connection.endpoint, path: path, query: query, region: region,
                                    accessKey: connection.accessKey, secretKey: connection.secretKey, payloadHash: payloadHash, headers: headers)
    }

    // MARK: - Validate without retaining credential-bearing errors
    private static func validate(_ response: URLResponse, status: Int) throws {
        guard let response = response as? HTTPURLResponse else { throw RemoteProviderError.invalidURL }
        if response.statusCode == 401 { throw RemoteProviderError.authFailed }
        if response.statusCode == 412 { throw Failure.objectExists }
        guard response.statusCode == status else {
            let region = response.value(forHTTPHeaderField: "x-amz-bucket-region")
            throw Failure.response(response.statusCode, region: region)
        }
    }
}
