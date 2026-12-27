// NetworkAuthService.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 21.02.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Keychain-backed credentials store for network hosts.
//              Saves/loads user+password per hostname using kSecClassInternetPassword.
//              Tries multiple hostname variants to match what Finder stores.

import Foundation
import NetworkKit
import Security

// MARK: - Credentials for one host
struct NetworkCredentials {
    let user: String
    let password: String
}

// MARK: - Keychain wrapper for network credentials
enum NetworkAuthService {

    private static let appCredentialPath = "/MiMiNavigator"
    private static let appCredentialLabelPrefix = "MiMiNavigator:"
    private static let knownHostSuffixes = [
        "._smb._tcp.local",
        "._afp._tcp.local",
        ".local.",
        ".local",
        ".fritz.box"
    ]

    private static func saveQuery(_ creds: NetworkCredentials, host: String) -> [CFString: Any] {
        [
            kSecClass: kSecClassInternetPassword,
            kSecAttrServer: host,
            kSecAttrAccount: creds.user,
            kSecAttrPath: appCredentialPath,
            kSecValueData: Data(creds.password.utf8),
            kSecAttrLabel: "\(appCredentialLabelPrefix) \(host)"
        ]
    }

    private static func identityQuery(host: String) -> [CFString: Any] {
        [
            kSecClass: kSecClassInternetPassword,
            kSecAttrServer: host,
            kSecAttrPath: appCredentialPath
        ]
    }

    private static func normalizedHost(_ host: String) -> String {
        host.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func usableHost(_ host: String) -> String? {
        let normalized = normalizedHost(host)
        guard !normalized.isEmpty, normalized != "(nil)" else { return nil }
        return normalized
    }

    private static func saveExact(_ creds: NetworkCredentials, for host: String) -> OSStatus {
        let attributes: [CFString: Any] = [kSecAttrAccount: creds.user, kSecValueData: Data(creds.password.utf8)]
        let status = SecItemUpdate(identityQuery(host: host) as CFDictionary, attributes as CFDictionary)
        guard status == errSecItemNotFound else { return status }
        return SecItemAdd(saveQuery(creds, host: host) as CFDictionary, nil)
    }

    // MARK: - Save credentials to Keychain (MiMiNavigator's own entry)
    @concurrent static func save(_ creds: NetworkCredentials, for host: String) async -> Bool {
        let normalized = normalizedHost(host)
        let keys = keychainKeys(for: normalized)

        guard !keys.isEmpty else {
            log.warning("[Auth] no usable Keychain keys for \(host)")
            return false
        }

        var savedKeys: [String] = []
        var lastError: OSStatus = errSecSuccess

        for key in keys {
            let status = saveExact(creds, for: key)
            if status == errSecSuccess {
                savedKeys.append(key)
            } else {
                lastError = status
                log.warning("[Auth] failed to save credentials for \(key): \(status)")
            }
        }

        if !savedKeys.isEmpty {
            log.info("[Auth] saved credentials for \(normalized) user=\(creds.user)")
            log.debug("[Auth] saved keys=\(savedKeys)")
        } else {
            log.warning("[Auth] failed to save credentials for \(normalized): \(lastError)")
        }
        return !savedKeys.isEmpty
    }

    // MARK: - Load credentials — tries MiMiNavigator-owned hostname variants
    // Host keys may look like:
    //   "kira-macpro"                      (plain name)
    //   "kira-macpro.local"                (mDNS)
    //   "kira-macpro._smb._tcp.local"      (Bonjour full)
    //   "kira-macpro.fritz.box"            (DHCP/DNS)
    @concurrent static func load(for host: String) async -> NetworkCredentials? {
        for key in keychainKeys(for: normalizedHost(host)) {
            if let creds = loadExact(for: key) {
                log.debug("[Auth] found credentials via key='\(key)' user=\(creds.user)")
                return creds
            }
        }
        log.debug("[Auth] no credentials in Keychain for \(host)")
        return nil
    }

    // MARK: - Delete all variants from Keychain
    @concurrent static func delete(for host: String) async {
        for key in keychainKeys(for: normalizedHost(host)) {
            let query = identityQuery(host: key)
            SecItemDelete(query as CFDictionary)
        }
        log.info("[Auth] deleted credentials for \(host) (all variants)")
    }

    // MARK: - Build authenticated smb URL
    static func authenticatedURL(host: NetworkHost) async -> URL? {
        let lookupHost = usableHost(host.hostName) ?? host.effectiveHostName
        guard let creds = await load(for: lookupHost) else { return host.mountURL }
        var c = URLComponents()
        c.scheme = host.serviceType == .afp ? "afp" : "smb"
        c.user = creds.user
        c.password = creds.password
        c.host = host.hostName
        if host.port != host.serviceType.defaultPort {
            c.port = host.port
        }
        c.path = "/"
        return c.url
    }

    @MainActor
    static func authenticatedURL(for shareURL: URL) async -> URL {
        guard let host = shareURL.host else { return shareURL }
        if let creds = await load(for: host) {
            return authenticatedURL(shareURL, user: creds.user, password: creds.password)
        }
        guard let server = configuredServer(for: shareURL) else { return shareURL }
        let password = await RemoteServerKeychain.loadPassword(for: server)
        guard !password.isEmpty else { return shareURL }
        return authenticatedURL(shareURL, user: server.user, password: password)
    }

    private static func authenticatedURL(_ shareURL: URL, user: String, password: String) -> URL {
        guard var components = URLComponents(url: shareURL, resolvingAgainstBaseURL: false) else { return shareURL }

        components.user = user
        components.password = password
        return components.url ?? shareURL
    }

    @MainActor
    private static func configuredServer(for shareURL: URL) -> RemoteServer? {
        guard let host = shareURL.host else { return nil }
        let scheme = shareURL.scheme?.lowercased() ?? ""
        let sharePath = normalizedPath(shareURL.path)
        return RemoteServerStore.shared.servers.first { server in
            guard server.remoteProtocol.urlScheme == scheme else { return false }
            guard normalizedHost(server.host) == normalizedHost(host) else { return false }
            guard !server.user.isEmpty else { return false }
            return configuredPathMatches(sharePath: sharePath, serverPath: normalizedPath(server.remotePath))
        }
    }

    private static func configuredPathMatches(sharePath: String, serverPath: String) -> Bool {
        guard serverPath != "/" else { return true }
        return sharePath == serverPath || sharePath.hasPrefix(serverPath + "/")
    }

    private static func normalizedPath(_ path: String) -> String {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "/" }
        let prefixed = trimmed.hasPrefix("/") ? trimmed : "/" + trimmed
        return prefixed.hasSuffix("/") && prefixed.count > 1 ? String(prefixed.dropLast()) : prefixed
    }

    // MARK: - Check App Credential Presence Without Reading Secrets
    @concurrent
    static func credentialStatus(for host: String) async -> String {
        var unknown = false
        for key in keychainKeys(for: host) {
            var query = identityQuery(host: key)
            query[kSecMatchLimit] = kSecMatchLimitOne
            query[kSecUseAuthenticationContext] = RemoteServerKeychain.nonInteractiveAuthenticationContext()
            let status = SecItemCopyMatching(query as CFDictionary, nil)
            if status == errSecSuccess { return "Saved" }
            if status != errSecItemNotFound { unknown = true }
        }
        return unknown ? "Unknown" : "Not found"
    }

    // MARK: - Private: exact Keychain lookup
    private static func loadExact(for key: String) -> NetworkCredentials? {
        let query: [CFString: Any] = [
            kSecClass:            kSecClassInternetPassword,
            kSecAttrServer:       key,
            kSecAttrPath:         appCredentialPath,
            kSecReturnAttributes: true,
            kSecReturnData:       true,
            kSecMatchLimit:       kSecMatchLimitOne,
            kSecUseAuthenticationContext: RemoteServerKeychain.nonInteractiveAuthenticationContext()
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let dict     = item as? [CFString: Any],
              let account  = dict[kSecAttrAccount] as? String,
              !account.isEmpty,
              account != "No user account",
              let data     = dict[kSecValueData] as? Data,
              let password = String(data: data, encoding: .utf8),
              !password.isEmpty
        else { return nil }
        return NetworkCredentials(user: account, password: password)
    }

    private static func stripKnownSuffix(from host: String) -> String {
        var base = normalizedHost(host)

        for suffix in knownHostSuffixes {
            if base.hasSuffix(suffix) {
                base = String(base.dropLast(suffix.count))
                break
            }
        }

        return base
    }

    // MARK: - Private: all Keychain key variants for a hostname
    private static func keychainKeys(for host: String) -> [String] {
        guard let usableOriginal = usableHost(host) else { return [] }

        let base = stripKnownSuffix(from: usableOriginal)
        let rawKeys: [String?] = [
            usableOriginal,
            usableHost(base),
            usableHost("\(base).local"),
            usableHost("\(base).local."),
            usableHost("\(base)._smb._tcp.local"),
            usableHost("\(base)._afp._tcp.local"),
            usableHost("\(base).fritz.box"),
        ]

        var seen: [String] = []
        var result: [String] = []

        for rawKey in rawKeys {
            guard let key = rawKey else { continue }
            let normalizedKey = normalizedHost(key)
            let lowercasedKey = normalizedKey.lowercased()
            guard !seen.contains(lowercasedKey) else { continue }

            seen.append(lowercasedKey)
            result.append(normalizedKey)
        }

        return result
    }
}
