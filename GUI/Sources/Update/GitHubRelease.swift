// GitHubRelease.swift
// MiMiNavigator
//
// Copyright © 2024-2026 Senatov. All rights reserved.
// Description: GitHub Releases API model and update checker.

import Foundation

// MARK: - GitHub Release Model
struct GitHubRelease: Codable {
    let tagName: String
    let name: String
    let body: String
    let htmlURL: String
    let publishedAt: String
    let assets: [GitHubAsset]
    // MARK: - Latest Disk Image for This Release
    var installableDMG: GitHubAsset? {
        let images = assets.filter { $0.name.lowercased().hasSuffix(".dmg") && $0.size > 0 && $0.downloadURL != nil }
        return images.max {
            let lhs = $0.releaseDate ?? .distantPast
            let rhs = $1.releaseDate ?? .distantPast
            return lhs == rhs ? ($0.id ?? 0) < ($1.id ?? 0) : lhs < rhs
        }
    }

    var normalizedVersion: String {
        tagName.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
    }
    
    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case publishedAt = "published_at"
        case assets
    }
}

struct GitHubAsset: Codable {
    private static let updateServiceURL: URL? = URL(string: "https://miminavi.tech")
    let id: Int?
    let name: String
    let browserDownloadURL: String
    let size: Int
    let digest: String?
    let createdAt: String?
    let updatedAt: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case browserDownloadURL = "browser_download_url"
        case size
        case digest
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
    var releaseDate: Date? {
        ISO8601DateFormatter().date(from: updatedAt ?? createdAt ?? "")
    }
    var downloadURL: URL? {
        guard let baseURL = Self.updateServiceURL,
              let url = URL(string: browserDownloadURL, relativeTo: baseURL)?.absoluteURL,
              url.scheme == "https" else { return nil }
        return url
    }
}
