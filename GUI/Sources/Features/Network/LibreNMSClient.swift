// LibreNMSClient.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.

import Foundation
import Network

// MARK: - LibreNMSClient
struct LibreNMSClient {
    let configuration: LibreNMSConfiguration

    // MARK: - Device
    struct Device: Decodable, Sendable {
        let deviceID: Int?
        let hostname: String
        let status: Int?
        let disabled: Int?
        let lastPolled: String?
        let os: String?
        let hardware: String?

        private enum CodingKeys: String, CodingKey {
            case deviceID = "device_id"
            case hostname, status, disabled, os, hardware
            case lastPolled = "last_polled"
        }

        // MARK: - Decode device
        init(from decoder: Decoder) throws {
            let fields = try decoder.container(keyedBy: CodingKeys.self)
            hostname = try fields.decode(String.self, forKey: .hostname)
            deviceID = Self.integer(.deviceID, in: fields)
            status = Self.integer(.status, in: fields)
            disabled = Self.integer(.disabled, in: fields)
            os = try? fields.decode(String.self, forKey: .os)
            hardware = try? fields.decode(String.self, forKey: .hardware)
            lastPolled = try fields.decodeIfPresent(String.self, forKey: .lastPolled)
        }

        // MARK: - Decode numeric API field
        private static func integer(_ key: CodingKeys, in fields: KeyedDecodingContainer<CodingKeys>) -> Int? {
            if let number = try? fields.decode(Int.self, forKey: key) { return number }
            if let number = try? fields.decode(String.self, forKey: key) { return Int(number) }
            if let flag = try? fields.decode(Bool.self, forKey: key) { return flag ? 1 : 0 }
            return nil
        }
    }

    // MARK: - API response
    private struct DevicesResponse: Decodable {
        let status: String
        let devices: [Device]
    }

    // MARK: - Client error
    enum Failure: LocalizedError {
        case invalidResponse
        case http(Int)
        case ambiguousDevice

        var errorDescription: String? {
            switch self {
                case .invalidResponse: "Invalid response from LibreNMS."
                case .http(401), .http(403): "LibreNMS denied access. Check the API token and its permissions."
                case .http(let code): "LibreNMS returned HTTP \(code)."
                case .ambiguousDevice: "Multiple LibreNMS devices match this address."
            }
        }
    }

    private static let session: URLSession = {
        let options = URLSessionConfiguration.ephemeral
        options.timeoutIntervalForRequest = 5
        options.timeoutIntervalForResource = 8
        options.httpShouldSetCookies = false
        return URLSession(configuration: options, delegate: RedirectBlocker(), delegateQueue: nil)
    }()

    // MARK: - Redirect blocker
    private final class RedirectBlocker: NSObject, URLSessionTaskDelegate {
        // MARK: - Reject redirects
        func urlSession(
            _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
        ) {
            completionHandler(nil)
        }
    }

    // MARK: - Test connection
    func testConnection() async throws {
        _ = try await devices(type: "device_id", query: "0")
    }

    // MARK: - Match device
    func device(ip: String, hostname: String) async throws -> Device? {
        let address = Self.normalizedAddress(ip)
        let name = Self.normalizedHost(hostname)
        if let address = address ?? Self.normalizedAddress(name),
           let type = Self.addressType(address) {
            let matches = try await devices(type: type, query: address)
            if let match = try Self.unique(matches) { return match }
        }
        if !name.isEmpty, name != "(nil)", !name.contains("@") {
            let matches = try await devices(type: "hostname", query: name)
            if let match = try Self.unique(matches.filter({ Self.normalizedHost($0.hostname) == name })) {
                return match
            }
        }
        guard let address, address != name else { return nil }
        let matches = try await devices(type: "hostname", query: address)
        return try Self.unique(matches.filter { Self.normalizedAddress($0.hostname) == address })
    }

    // MARK: - Normalize IP literal
    private static func normalizedAddress(_ value: String) -> String? {
        let address = value.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
            .components(separatedBy: "%")[0]
        if let ipv4 = IPv4Address(address) { return ipv4.debugDescription }
        if let ipv6 = IPv6Address(address) { return ipv6.debugDescription }
        return nil
    }

    // MARK: - Identify IP version
    private static func addressType(_ address: String) -> String? {
        if IPv4Address(address) != nil { return "ipv4" }
        if IPv6Address(address) != nil { return "ipv6" }
        return nil
    }

    // MARK: - Normalize DNS name
    private static func normalizedHost(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased()
    }

    // MARK: - Resolve unique match
    private static func unique(_ matches: [Device]) throws -> Device? {
        guard matches.count <= 1 else { throw Failure.ambiguousDevice }
        return matches.first
    }

    // MARK: - Query devices
    private func devices(type: String, query: String) async throws -> [Device] {
        let endpoint = configuration.server.appending(path: "api/v0/devices")
        var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "type", value: type), URLQueryItem(name: "query", value: query)]
        guard let url = components?.url else { throw Failure.invalidResponse }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(configuration.token, forHTTPHeaderField: "X-Auth-Token")
        let (data, response) = try await Self.session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw Failure.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw Failure.http(http.statusCode) }
        guard let payload = try? JSONDecoder().decode(DevicesResponse.self, from: data),
              payload.status == "ok" else { throw Failure.invalidResponse }
        return payload.devices
    }
}
