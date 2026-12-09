// LibreNMSConfiguration.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.

import Foundation
import Security

// MARK: - LibreNMSConfiguration
struct LibreNMSConfiguration: Codable, Sendable {
    let server: URL
    let token: String

    private static let keychainQuery: [String: String] = [
        kSecClass as String: kSecClassGenericPassword as String,
        kSecAttrService as String: "Senatov.MiMiNavigator.LibreNMS",
        kSecAttrAccount as String: "connection"
    ]

    // MARK: - Configuration error
    enum Failure: LocalizedError {
        case invalidServer
        case invalidToken
        case keychain(OSStatus)

        var errorDescription: String? {
            switch self {
                case .invalidServer: "Enter the HTTPS address of the LibreNMS installation."
                case .invalidToken: "Enter a valid LibreNMS API token."
                case .keychain(let status): "Could not access the LibreNMS settings in Keychain (\(status))."
            }
        }
    }

    // MARK: - Validate settings
    init(serverAddress: String, token: String) throws {
        guard let parts = URLComponents(string: serverAddress.trimmingCharacters(in: .whitespacesAndNewlines)),
              parts.scheme?.lowercased() == "https", let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              let server = parts.url else { throw Failure.invalidServer }
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty, token.utf8.allSatisfy({ (33...126).contains($0) }) else { throw Failure.invalidToken }
        self.server = server
        self.token = token
    }

    // MARK: - Load connection
    static func load() throws -> Self? {
        var query: [String: Any] = keychainQuery
        query[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw Failure.keychain(status) }
        guard let data = item as? Data else { throw Failure.keychain(errSecDecode) }
        return try JSONDecoder().decode(Self.self, from: data)
    }

    // MARK: - Save connection
    func save() throws {
        let data = try JSONEncoder().encode(self)
        let attributes = [kSecValueData as String: data]
        var status = SecItemUpdate(Self.keychainQuery as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var query: [String: Any] = Self.keychainQuery
            query[kSecValueData as String] = data
            status = SecItemAdd(query as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Failure.keychain(status) }
    }

    // MARK: - Remove connection
    static func remove() throws {
        let status = SecItemDelete(keychainQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure.keychain(status) }
    }
}
