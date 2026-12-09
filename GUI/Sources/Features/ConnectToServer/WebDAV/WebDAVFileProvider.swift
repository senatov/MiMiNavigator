import FileModelKit
import Foundation
import Synchronization

// MARK: - WebDAVFileProvider
final class WebDAVFileProvider: RemoteFileProvider, Sendable {
    private struct Connection: Sendable {
        let origin: URLComponents
        let mountPath: String
        let rootPath: String
        let authorization: String
    }

    // MARK: - WebDAV failure
    enum Failure: LocalizedError {
        case response(String, Int)
        case directoryNotEmpty
        case unsupportedLocalItem

        var errorDescription: String? {
            switch self {
                case let .response(method, code): "WebDAV \(method) returned HTTP \(code)."
                case .directoryNotEmpty: "The WebDAV directory is not empty."
                case .unsupportedLocalItem: "Only regular files and directories can be uploaded to WebDAV."
            }
        }
    }

    private let state = Mutex<Connection?>(nil)
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 30
        return URLSession(configuration: configuration, delegate: RedirectBlocker(), delegateQueue: nil)
    }()

    // MARK: - Redirect blocker
    private final class RedirectBlocker: NSObject, URLSessionTaskDelegate {
        // MARK: - Reject redirects
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    var isConnected: Bool { state.withLock { $0 != nil } }
    var mountPath: String { state.withLock { $0?.mountPath ?? "" } }

    // MARK: - Connect
    @concurrent
    func connect(host: String, port: Int, user: String, password: String, remotePath: String) async throws {
        guard !host.isEmpty, (1...65535).contains(port), !user.contains(":") else { throw RemoteProviderError.invalidURL }
        var origin = URLComponents()
        origin.scheme = "https"
        origin.host = host
        origin.port = port == 443 ? nil : port
        var virtual = origin
        virtual.scheme = RemoteProtocol.webdav.urlScheme
        virtual.user = user.isEmpty ? nil : user
        virtual.path = try Self.path(remotePath, directory: false)
        guard let mountPath = virtual.url?.absoluteString else { throw RemoteProviderError.invalidURL }
        let encoded = Data("\(user):\(password)".utf8).base64EncodedString()
        let connection = Connection(origin: origin, mountPath: mountPath, rootPath: virtual.path,
                                    authorization: user.isEmpty && password.isEmpty ? "" : "Basic " + encoded)
        _ = try await listing(remotePath, connection: connection)
        try Task.checkCancellation()
        state.withLock { $0 = connection }
    }

    // MARK: - Disconnect
    @concurrent
    func disconnect() async {
        state.withLock { $0 = nil }
        session.invalidateAndCancel()
    }

    // MARK: - List directory
    @concurrent
    func listDirectory(_ path: String) async throws -> [RemoteFileItem] {
        try await listing(path, connection: requireConnection())
    }

    // MARK: - Download to a unique temporary directory
    @concurrent
    func downloadFile(remotePath: String) async throws -> URL {
        let temporary = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: false)
        let destination = temporary.appending(path: (remotePath as NSString).lastPathComponent)
        do {
            try await downloadToLocal(remotePath: remotePath, localPath: destination.path, recursive: false)
            return destination
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            throw error
        }
    }

    // MARK: - Download file or directory
    @concurrent
    func downloadToLocal(remotePath: String, localPath: String, recursive: Bool) async throws {
        let destination = URL(fileURLWithPath: localPath)
        let manager = FileManager.default
        if recursive {
            let children = try await listDirectory(remotePath)
            try manager.createDirectory(at: destination, withIntermediateDirectories: true)
            for child in children {
                try Task.checkCancellation()
                try await downloadToLocal(remotePath: child.path, localPath: destination.appending(path: child.name).path,
                                          recursive: child.isDirectory)
            }
            return
        }
        let request = try request("GET", remotePath, connection: requireConnection())
        let (temporary, response) = try await session.download(for: request)
        defer { try? manager.removeItem(at: temporary) }
        try Self.validate(response, method: "GET", expected: [200])
        try manager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if manager.fileExists(atPath: destination.path) {
            _ = try manager.replaceItemAt(destination, withItemAt: temporary)
        } else {
            try manager.moveItem(at: temporary, to: destination)
        }
    }

    // MARK: - Upload file or directory
    @concurrent
    func uploadToRemote(localPath: String, remotePath: String, recursive: Bool) async throws {
        let source = URL(fileURLWithPath: localPath)
        let values = try source.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey])
        guard values.isSymbolicLink != true else { throw Failure.unsupportedLocalItem }
        if values.isDirectory == true, recursive {
            try await createDirectory(at: remotePath)
            for child in try FileManager.default.contentsOfDirectory(at: source, includingPropertiesForKeys: [.isDirectoryKey]) {
                try Task.checkCancellation()
                let isDirectory = try child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
                try await uploadToRemote(localPath: child.path, remotePath: try Self.path(remotePath, directory: true) + child.lastPathComponent,
                                         recursive: isDirectory)
            }
            return
        }
        guard values.isRegularFile == true else { throw Failure.unsupportedLocalItem }
        let request = try request("PUT", remotePath, connection: requireConnection())
        let (_, response) = try await session.upload(for: request, fromFile: source)
        try Self.validate(response, method: "PUT", expected: [200, 201, 204])
    }

    // MARK: - Create empty file without overwriting
    @concurrent
    func createFile(at remotePath: String) async throws {
        var request = try request("PUT", remotePath, connection: requireConnection())
        request.setValue("*", forHTTPHeaderField: "If-None-Match")
        request.httpBody = Data()
        _ = try await send(request, expected: [200, 201, 204])
    }

    // MARK: - Create directory
    @concurrent
    func createDirectory(at remotePath: String) async throws {
        let request = try request("MKCOL", remotePath, directory: true, connection: requireConnection())
        _ = try await send(request, expected: [201])
    }

    // MARK: - Delete file or collection
    @concurrent
    func deleteItem(at remotePath: String, recursive: Bool) async throws {
        let connection = try requireConnection()
        let path = try Self.path(remotePath, directory: false)
        guard path != connection.rootPath else { throw RemoteProviderError.invalidURL }
        let parent = (path as NSString).deletingLastPathComponent
        guard let item = try await listing(parent, connection: connection).first(where: { $0.path == path }) else {
            throw CocoaError(.fileNoSuchFile)
        }
        if item.isDirectory && !recursive { throw Failure.directoryNotEmpty }
        let request = try request("DELETE", path, directory: item.isDirectory, connection: connection)
        _ = try await send(request, expected: [200, 204])
    }

    // MARK: - Move or rename without overwriting
    @concurrent
    func move(from source: String, to destination: String, isDirectory: Bool) async throws {
        let connection = try requireConnection()
        guard try Self.path(source, directory: false) != connection.rootPath else {
            throw RemoteProviderError.invalidURL
        }
        var request = try request("MOVE", source, directory: isDirectory, connection: connection)
        let target = try self.request("MOVE", destination, directory: isDirectory, connection: connection)
        request.setValue(target.url?.absoluteString, forHTTPHeaderField: "Destination")
        request.setValue("F", forHTTPHeaderField: "Overwrite")
        _ = try await send(request, expected: [201, 204])
    }

    // MARK: - Request listing
    private func listing(_ path: String, connection: Connection) async throws -> [RemoteFileItem] {
        var request = try request("PROPFIND", path, directory: true, connection: connection)
        request.setValue("1", forHTTPHeaderField: "Depth")
        request.setValue("application/xml; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(#"<d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/><d:getcontentlength/><d:getlastmodified/></d:prop></d:propfind>"#.utf8)
        let data = try await send(request, expected: [207])
        guard let url = request.url else { throw RemoteProviderError.invalidURL }
        return try WebDAVListing(directory: url).parse(data)
    }

    // MARK: - Read active connection
    private func requireConnection() throws -> Connection {
        guard let connection = state.withLock({ $0 }) else { throw RemoteProviderError.notConnected }
        return connection
    }

    // MARK: - Encode path components
    private static func path(_ path: String, directory: Bool) throws -> String {
        let parts = path.split(separator: "/")
        guard !parts.contains(where: { $0 == "." || $0 == ".." || $0.contains("\0") }) else { throw RemoteProviderError.invalidURL }
        let path = "/" + parts.joined(separator: "/")
        return directory && path != "/" ? path + "/" : path
    }

    // MARK: - Construct HTTPS request
    private func request(_ method: String, _ path: String, directory: Bool = false, connection: Connection) throws -> URLRequest {
        var url = connection.origin
        url.path = try Self.path(path, directory: directory)
        guard url.path.split(separator: "/").starts(with: connection.rootPath.split(separator: "/")),
              let destination = url.url else { throw RemoteProviderError.invalidURL }
        var request = URLRequest(url: destination)
        request.httpMethod = method
        if !connection.authorization.isEmpty {
            request.setValue(connection.authorization, forHTTPHeaderField: "Authorization")
        }
        return request
    }

    // MARK: - Send request and validate response
    private func send(_ request: URLRequest, expected: Set<Int>) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        try Self.validate(response, method: request.httpMethod ?? "", expected: expected)
        return data
    }

    // MARK: - Validate method-specific HTTP success
    private static func validate(_ response: URLResponse, method: String, expected: Set<Int>) throws {
        guard let status = (response as? HTTPURLResponse)?.statusCode else { throw RemoteProviderError.invalidURL }
        if status == 401 { throw RemoteProviderError.authFailed }
        guard expected.contains(status) else { throw Failure.response(method, status) }
    }
}
