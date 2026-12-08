// GoogleDriveClientSecretStore.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Stores explicitly configured Google Drive OAuth client credentials.

import Foundation

// MARK: - GoogleDriveClientSecretStore

enum GoogleDriveClientSecretStore {

    // MARK: - Local Client Secret

    static func localClientSecret() -> String {
        GoogleDriveOAuthConfig.localClientSecret ?? ""
    }

    // MARK: - Save Local Client Secret

    static func saveLocalClientSecret(_ secret: String) throws {
        let trimmed = secret.trimmedConfigurationInput
        guard trimmed.isEmpty == false else {
            try deleteLocalCredentials()
            return
        }
        let payload = ["client_secret": trimmed]
        let data = try JSONEncoder().encode(payload)
        try writeLocalCredentials(data)
    }

    // MARK: - Delete Local Credentials

    static func deleteLocalCredentials() throws {
        let url = GoogleDriveOAuthConfig.localCredentialsURL
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }

    // MARK: - Write Local Credentials

    private static func writeLocalCredentials(_ data: Data) throws {
        let url = GoogleDriveOAuthConfig.localCredentialsURL
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
