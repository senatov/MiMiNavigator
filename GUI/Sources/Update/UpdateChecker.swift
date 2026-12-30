// UpdateChecker.swift
// MiMiNavigator
//
// Copyright © 2024-2026 Senatov. All rights reserved.
// Description: Checks GitHub Releases for app updates.

import AppKit
import Foundation

// MARK: - UpdateChecker
@MainActor
final class UpdateChecker: ObservableObject {
    enum AvailabilityReason: String {
        case newerVersion
        case replacedAsset
        case newerSameVersionBuild
    }
    static let shared = UpdateChecker()

    @Published var latestRelease: GitHubRelease?
    @Published var updateAvailable: Bool = false
    @Published var availabilityReason: AvailabilityReason?
    @Published var isChecking: Bool = false
    @Published var isInstalling: Bool = false
    @Published var installStatus: String?
    @Published var error: String?

    private var apiURL: URL? {
        let macOSMajor = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        return URL(string: "https://miminavi.tech/api/github/release?project=navigator&channel=latest&macos=\(macOSMajor)")
    }
    
    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
    }
    
    private init() {
        UpdateAssetIdentityStore.reconcilePendingInstallation(currentVersion: currentVersion)
    }

    // MARK: - Check for Updates
    func checkForUpdates() async {
        guard !isChecking, !isInstalling, !Task.isCancelled else { return }
        guard let apiURL else {
            log.error("[Update] invalid API URL")
            error = "Invalid update service URL"
            return
        }
        log.info("[Update] check started current=\(currentVersion) url=\(apiURL.absoluteString)")
        isChecking = true
        latestRelease = nil
        updateAvailable = false
        availabilityReason = nil
        error = nil
        defer { isChecking = false }
        do {
            var request = URLRequest(url: apiURL, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData)
            request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("MiMiNavigator/\(currentVersion)", forHTTPHeaderField: "User-Agent")
            request.timeoutInterval = 15
            let (data, response) = try await URLSession.shared.data(for: request)
            guard !Task.isCancelled else { return }
            guard let httpResponse = response as? HTTPURLResponse else {
                error = "Invalid response"
                log.error("[Update] check failed: invalid response")
                return
            }
            log.info("[Update] check response status=\(httpResponse.statusCode) bytes=\(data.count)")
            guard httpResponse.statusCode == 200 else {
                error = "Update service error: \(httpResponse.statusCode)"
                log.warning("[Update] service error status=\(httpResponse.statusCode)")
                return
            }
            let release = try JSONDecoder().decode(GitHubRelease.self, from: data)
            latestRelease = release
            let latestVersion = release.normalizedVersion
            availabilityReason = availabilityReason(for: release)
            updateAvailable = availabilityReason != nil
            let assets = release.assets.map { "\($0.name):\($0.size)" }.joined(separator: ",")
            log.info("[Update] check decoded tag=\(release.tagName) assets=[\(assets)]")
            log.info("[Update] current=\(currentVersion) latest=\(latestVersion) updateAvailable=\(updateAvailable) reason=\(availabilityReason?.rawValue ?? "none")")
        } catch {
            guard !Task.isCancelled else { return }
            self.error = error.localizedDescription
            log.error("[Update] check failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Version Comparison
    static func isNewer(_ latest: String, than current: String) -> Bool {
        let latestParts = latest.split(separator: ".").compactMap { Int($0) }
        let currentParts = current.split(separator: ".").compactMap { Int($0) }
        let correctedLine = correctedVersion(latestParts)
        let legacyLine = currentParts.count > 3 && currentParts.prefix(3) == [0, 9, 9]
        if correctedLine && (legacyLine || current == "9.9.1") { return true }
        if latestParts.count > 3 && latestParts.prefix(3) == [0, 9, 9] && correctedVersion(currentParts) { return false }
        
        for i in 0..<max(latestParts.count, currentParts.count) {
            let l = i < latestParts.count ? latestParts[i] : 0
            let c = i < currentParts.count ? currentParts[i] : 0
            if l > c { return true }
            if l < c { return false }
        }
        return false
    }
    // MARK: - Corrected Version Line
    private static func correctedVersion(_ parts: [Int]) -> Bool {
        (parts.count == 3 || parts.count == 4) && parts.prefix(2) == [0, 9]
    }
    // MARK: - Asset Comparison
    private func availabilityReason(for release: GitHubRelease) -> AvailabilityReason? {
        if Self.isDevelopmentBundle(Bundle.main.bundleURL) {
            log.info("[Update] release replacement disabled for development bundle='\(Bundle.main.bundleURL.path)'")
            return nil
        }
        if Self.isNewer(release.normalizedVersion, than: currentVersion) { return .newerVersion }
        guard release.normalizedVersion == currentVersion, let asset = preferredAsset(in: release) else { return nil }
        let remoteFingerprint = UpdateAssetIdentityStore.assetFingerprint(asset)
        if let installed = UpdateAssetIdentityStore.installedIdentity(), installed.version == currentVersion {
            guard installed.assetFingerprint != remoteFingerprint else { return nil }
            if let date = installed.assetDate, let remote = asset.releaseDate, remote < date { return nil }
            return .replacedAsset
        }
        guard let localBuildDate = UpdateAssetIdentityStore.localBuildDate(), let remoteDate = asset.releaseDate else {
            log.warning("[Update] same-version asset comparison has no installed fingerprint or usable dates")
            return nil
        }
        let delta = remoteDate.timeIntervalSince(localBuildDate)
        log.info("[Update] same-version fallback localBuild='\(localBuildDate)' remoteAsset='\(remoteDate)' delta=\(Int(delta))s")
        return delta > UpdateAssetIdentityStore.initialReleaseUploadTolerance ? .newerSameVersionBuild : nil
    }
    static func isDevelopmentBundle(_ bundleURL: URL) -> Bool {
        bundleURL.standardizedFileURL.pathComponents.contains("DerivedData")
    }
    private func preferredAsset(in release: GitHubRelease) -> GitHubAsset? {
        release.installableDMG
            ?? release.assets.first { $0.name.lowercased().hasSuffix(".zip") }
            ?? release.assets.first
    }
    
    // MARK: - Download Asset
    var dmgAsset: GitHubAsset? {
        latestRelease?.installableDMG
    }
    
    var zipAsset: GitHubAsset? {
        latestRelease?.assets.first { $0.name.hasSuffix(".zip") }
    }
    
    var downloadAsset: GitHubAsset? {
        dmgAsset ?? zipAsset ?? latestRelease?.assets.first
    }
    
    func openReleasePage() {
        guard let release = latestRelease,
              let url = URL(string: release.htmlURL) else { return }
        NSWorkspace.shared.open(url)
    }
    
    func downloadUpdate() {
        guard let asset = downloadAsset,
              let url = asset.downloadURL else {
            openReleasePage()
            return
        }
        NSWorkspace.shared.open(url)
    }

    // MARK: - Reject Older Offers During an Install Refresh
    static func canReplaceOffer(_ previous: GitHubRelease, with fresh: GitHubRelease) -> Bool {
        guard let asset = fresh.installableDMG else { return false }
        if previous.normalizedVersion != fresh.normalizedVersion {
            return isNewer(fresh.normalizedVersion, than: previous.normalizedVersion)
        }
        guard let old = previous.installableDMG, let date = old.releaseDate else { return true }
        return (asset.releaseDate ?? .distantPast) >= date
    }

    // MARK: - Install Update
    func installUpdate() async {
        guard !Task.isCancelled, updateAvailable, !isChecking, !isInstalling, let offer = latestRelease else { return }
        // The panel may have been open across several releases or same-tag rebuilds.
        await checkForUpdates()
        guard !Task.isCancelled, error == nil, updateAvailable else { return }
        guard let release = latestRelease, let asset = dmgAsset else {
            error = "No installable DMG was found"
            log.error("[Update] install requested but no DMG asset is available")
            return
        }
        guard Self.canReplaceOffer(offer, with: release) else {
            updateAvailable = false
            error = "The update service returned an older build. Please check again."
            return
        }
        log.info("[Update] install requested tag=\(release.tagName) asset=\(asset.name) size=\(asset.size) digest=\(asset.digest ?? "nil")")
        isInstalling = true
        installStatus = "Downloading update..."
        error = nil
        do {
            try await UpdateInstaller.install(release: release, asset: asset) { [weak self] status in
                log.info("[Update] status: \(status)")
                Task { @MainActor in self?.installStatus = status }
            }
        } catch {
            self.error = error.localizedDescription
            installStatus = nil
            isInstalling = false
            log.error("[Update] install failed: \(error.localizedDescription)")
        }
    }
}
