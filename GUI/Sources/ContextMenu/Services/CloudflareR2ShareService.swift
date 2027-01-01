// CloudflareR2ShareService.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Uploads media to a public R2 bucket and copies its direct URL.

import AppKit
import Foundation
import UniformTypeIdentifiers

// MARK: - CloudflareR2ShareService
@MainActor
enum CloudflareR2ShareService {
    // MARK: - Media Eligibility
    static func isMedia(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .image) || type.conforms(to: .movie) || type.conforms(to: .audio)
    }
    // MARK: - Copy Share Link
    static func copyShareLink(for source: URL) async -> Bool {
        guard let operationLease = ProgressOperationGate.shared.acquire("cloudflare-share") else { return false }
        defer { ProgressOperationGate.shared.release(operationLease) }
        let panel = ProgressPanel.shared
        panel.show(icon: "cloud.fill", title: "Share+Link: \(source.lastPathComponent)", status: "Uploading to Cloudflare R2…", operationKey: "cloudflare-r2-share", cancelHandler: { CloudLinkService.cancelActiveShare() })
        panel.updateProgress(nil)
        panel.appendKeyValueLog("Source", value: source.path)
        do {
            guard isMedia(source) else { throw R2ShareError.unsupportedFile }
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: source.path, isDirectory: &isDirectory), !isDirectory.boolValue else { throw R2ShareError.missingFile }
            let config = try R2Configuration.load()
            let key = "miminavi/\(UUID().uuidString)/\(source.lastPathComponent)"
            let request = try R2Signer.uploadRequest(config: config, key: key, contentType: UTType(filenameExtension: source.pathExtension)?.preferredMIMEType ?? "application/octet-stream")
            panel.appendLog("Uploading media to R2…")
            let (_, response) = try await URLSession.shared.upload(for: request, fromFile: source)
            try Task.checkCancellation()
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else { throw R2ShareError.uploadFailed((response as? HTTPURLResponse)?.statusCode ?? 0) }
            let directURL = config.publicURL.appending(path: key).absoluteString
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(directURL, forType: .string)
            panel.appendKeyValueLog("Direct URL", value: directURL)
            panel.finish(success: true, message: "Share+Link ready: direct URL copied")
            FileOperationOutcomePresenter.success(.shareLink, resultURL: URL(string: directURL), displayName: "for \(source.lastPathComponent)")
            log.info("[CloudLink] R2 upload completed key='\(key)'")
            return true
        } catch is CancellationError {
            panel.finish(success: false, message: "Share+Link cancelled")
            FileOperationOutcomePresenter.cancelled(.shareLink)
            return false
        } catch {
            panel.appendLog("❌ \(error.localizedDescription)")
            panel.finish(success: false, message: "Cloudflare R2 Share+Link failed")
            FileOperationOutcomePresenter.failure(.shareLink, error: error)
            log.error("[CloudLink] R2 upload failed: \(error.localizedDescription)")
            return false
        }
    }
}

// MARK: - R2Configuration
private struct R2Configuration {
    let accountID: String
    let bucket: String
    let publicURL: URL
    let accessKeyID: String
    let secretAccessKey: String
    // MARK: - Load
    static func load() throws -> Self {
        let saved = try CloudLinkCredentialsStore.load()
        guard let accountID = saved.r2AccountID?.trimmingCharacters(in: .whitespacesAndNewlines), accountID.range(of: "^[0-9a-fA-F]{32}$", options: .regularExpression) != nil,
              let bucket = saved.r2Bucket?.trimmingCharacters(in: .whitespacesAndNewlines), bucket.range(of: "^[a-z0-9][a-z0-9.-]*$", options: .regularExpression) != nil,
              let rawURL = saved.r2PublicURL?.trimmingCharacters(in: .whitespacesAndNewlines), let publicURL = URL(string: rawURL), publicURL.scheme == "https", publicURL.host != nil, publicURL.user == nil, publicURL.password == nil, publicURL.query == nil, publicURL.fragment == nil,
              let accessKeyID = saved.r2AccessKeyID, !accessKeyID.isEmpty,
              let secretAccessKey = saved.r2SecretAccessKey, !secretAccessKey.isEmpty else { throw R2ShareError.invalidConfiguration }
        return Self(accountID: accountID, bucket: bucket, publicURL: publicURL, accessKeyID: accessKeyID, secretAccessKey: secretAccessKey)
    }
}

// MARK: - R2Signer
private enum R2Signer {
    // MARK: - Upload Request
    static func uploadRequest(config: R2Configuration, key: String, contentType: String) throws -> URLRequest {
        var endpoint = URLComponents()
        endpoint.scheme = "https"
        endpoint.host = "\(config.accountID).r2.cloudflarestorage.com"
        var request = try S3RequestSigner.request(
            method: "PUT", endpoint: endpoint, path: "/\(config.bucket)/\(key)",
            region: "auto", accessKey: config.accessKeyID, secretKey: config.secretAccessKey
        )
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        return request
    }
}

// MARK: - R2ShareError
private enum R2ShareError: LocalizedError {
    case invalidConfiguration
    case unsupportedFile
    case missingFile
    case uploadFailed(Int)
    var errorDescription: String? {
        switch self {
        case .invalidConfiguration: "Configure the R2 account, bucket, public URL and S3 keys in Cloud Share+Link settings."
        case .unsupportedFile: "Cloudflare R2 Share+Link accepts image, video and audio files."
        case .missingFile: "The source media file is missing or is a directory."
        case .uploadFailed(let code): "R2 rejected the upload (HTTP \(code)). Check the bucket and Object Read & Write key."
        }
    }
}
