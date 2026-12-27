// SmartIconService.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 11.08.2024.
// Copyright © 2024-2026 Senatov. All rights reserved.
// Description: Smart icon resolution with fallback chain.
//              Extracted from FileRowView — pure service logic, no SwiftUI.
//              Priority: Encrypted archive → Registered document artwork →
//              Special types → Associated app → Format-labelled fallback.

import AppKit
import FileModelKit
import UniformTypeIdentifiers

// MARK: - SmartIconService
enum SmartIconService {

    // MARK: - Icon cache
    nonisolated(unsafe) private static let iconCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 192
        cache.totalCostLimit = 12 * 1_024 * 1_024
        return cache
    }()

    // MARK: - Clear Memory Cache
    @MainActor
    static func clearMemoryCache() {
        iconCache.removeAllObjects()
        AliasIconComposer.clearMemoryCache()
        OSHiddenIconComposer.clearMemoryCache()
    }

    // MARK: - Shared icon identity
    @MainActor
    private static func cacheKey(for file: CustomFile, size: CGFloat, displayScale: CGFloat) -> NSString {
        let extKey =
            (
                file.isDirectory
                    ? "dir:\(file.urlValue.standardizedFileURL.path)"
                    : file.urlValue.pathExtension.lowercased() + (file.isSymbolicLink ? "_sym" : "")
            ) as NSString
        return "\(file.urlValue.isFileURL):\(displayScale):\(extKey):\(Int((size * 10).rounded()))" as NSString
    }

    // MARK: - Resolve uncached file and directory artwork away from the UI thread
    @MainActor
    static func rowIcon(for file: CustomFile, size: CGFloat, displayScale: CGFloat) async -> NSImage? {
        let url = file.urlValue
        guard url.isFileURL, !file.isSymbolicLink, file.isDirectory || !file.isArchiveFile else {
            return icon(for: file, size: size, displayScale: displayScale)
        }
        let key = cacheKey(for: file, size: size, displayScale: displayScale)
        if let cached = iconCache.object(forKey: key) { return cached }
        let pixels = max(1, Int((size * displayScale).rounded()))
        let artwork = await IconRenderer.shared.render(url: url, directory: file.isDirectory, pixels: pixels)
        guard !Task.isCancelled else { return nil }
        let iconSize = NSSize(width: size, height: size)
        guard let artwork else { return remoteIcon(for: file, size: iconSize, displayScale: displayScale) }
        let image = NSImage(cgImage: artwork, size: iconSize)
        let result = file.isDirectory && file.isOSHiddenOnly
            ? OSHiddenIconComposer.compose(url: url, size: iconSize, artwork: image)
            : SystemIconNormalizer.normalize(image, size: iconSize, displayScale: displayScale)
        iconCache.setObject(result, forKey: key, cost: iconCost(for: iconSize))
        return result
    }

    // MARK: - Serialize IconServices requests and transfer only immutable pixels
    private actor IconRenderer {
        static let shared = IconRenderer()

        // MARK: - Render file or directory
        func render(url: URL, directory: Bool, pixels: Int) -> CGImage? {
            guard !Task.isCancelled, FileManager.default.fileExists(atPath: url.path) else { return nil }
            let image = directory
                ? NSWorkspace.shared.icon(forFile: url.path)
                : SmartIconService.fileTypeIcon(for: url.pathExtension.lowercased(), localURL: url)
            return SystemIconNormalizer.sourceImage(from: image, pixels: pixels)
        }
    }

    // MARK: - Primary API: icon for CustomFile
    @MainActor
    static func icon(
        for file: CustomFile,
        content: IconContentInspection = .init(),
        size: CGFloat = SystemIconNormalizer.logicalSize.width,
        displayScale: CGFloat = NSScreen.main?.backingScaleFactor ?? 2
    ) -> NSImage {
        let started = ContinuousClock.now
        defer {
            let elapsed = started.duration(to: .now)
            if elapsed >= .milliseconds(100) {
                log.warning("[SmartIcon] slow icon directory=\(file.isDirectory) extension=\(file.urlValue.pathExtension) elapsed=\(elapsed)")
            }
        }
        let iconSize = NSSize(width: size, height: size)
        let sizedKey = cacheKey(for: file, size: size, displayScale: displayScale)
        if content.kind == .unknown, !content.isEncrypted, let cached = iconCache.object(forKey: sizedKey) {
            return cached
        }
        let url = file.urlValue
        let workspace = NSWorkspace.shared
        if !url.isFileURL || !FileManager.default.fileExists(atPath: url.path) {
            let icon = remoteIcon(for: file, size: iconSize, displayScale: displayScale)
            // A missing local file must not seed the extension cache with a placeholder.
            if !url.isFileURL {
                iconCache.setObject(icon, forKey: sizedKey, cost: iconCost(for: iconSize))
            }
            return icon
        }
        if file.isSymbolicLink {
            return AliasIconComposer.compose(symlinkURL: url, size: iconSize)
        }
        if file.isDirectory {
            // OS-hidden dirs (~/Library etc.) — eye.slash badge
            if file.isOSHiddenOnly {
                let icon = OSHiddenIconComposer.compose(url: url, size: iconSize)
                iconCache.setObject(icon, forKey: sizedKey, cost: iconCost(for: iconSize))
                return icon
            }
            let icon = SystemIconNormalizer.normalize(workspace.icon(forFile: url.path), size: iconSize, displayScale: displayScale)
            iconCache.setObject(icon, forKey: sizedKey, cost: iconCost(for: iconSize))
            return icon
        }
        let pathExtension = url.pathExtension.lowercased()
        if file.isArchiveFile && content.isEncrypted {
            return archiveIcon(for: pathExtension, isEncrypted: true, size: iconSize, displayScale: displayScale)
        }
        if file.isArchiveFile {
            let icon = archiveIcon(for: pathExtension, isEncrypted: false, size: iconSize, displayScale: displayScale)
            iconCache.setObject(icon, forKey: sizedKey, cost: iconCost(for: iconSize))
            return icon
        }
        if pathExtension.isEmpty {
            let detected = content.kind
            if detected != .unknown {
                return sfSymbolIcon(detected.sfSymbol, size: iconSize)
            }
        }
        let icon = fileTypeIcon(for: pathExtension, localURL: url)
        let normalized = SystemIconNormalizer.normalize(icon, size: iconSize, displayScale: displayScale)
        iconCache.setObject(normalized, forKey: sizedKey, cost: iconCost(for: iconSize))
        return normalized
    }

    // MARK: - Icon Cost
    private static func iconCost(for size: NSSize) -> Int {
        Int(size.width * size.height * 16)
    }

    // MARK: - URL-based API (for FindFilesResultsView and other callers)
    @MainActor
    static func icon(for url: URL, size: NSSize = NSSize(width: 128, height: 128)) -> NSImage {
        let workspace = NSWorkspace.shared
        let ext = url.pathExtension.lowercased()
        var isDir: ObjCBool = false
        guard url.isFileURL, FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else {
            if ArchiveExtensions.isArchive(ext) {
                return archiveIcon(for: ext, isEncrypted: false, size: size)
            }
            return SystemIconNormalizer.normalize(fileTypeIcon(for: ext), size: size)
        }
        if (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true {
            return AliasIconComposer.compose(symlinkURL: url, size: size)
        }
        if isDir.boolValue {
            return SystemIconNormalizer.normalize(workspace.icon(forFile: url.path), size: size)
        }
        if ArchiveExtensions.isArchive(ext) {
            return archiveIcon(for: ext, isEncrypted: false, size: size)
        }
        return SystemIconNormalizer.normalize(fileTypeIcon(for: ext, localURL: url), size: size)
    }

    // MARK: - Remote file icon
    @MainActor
    private static func remoteIcon(for file: CustomFile, size: NSSize, displayScale: CGFloat) -> NSImage {
        if file.isDirectory || file.isSymbolicDirectory {
            return SystemIconNormalizer.normalize(NSWorkspace.shared.icon(for: .folder), size: size, displayScale: displayScale)
        }
        let ext = file.fileExtension.lowercased()
        if ArchiveExtensions.isArchive(ext) {
            return archiveIcon(for: ext, isEncrypted: false, size: size, displayScale: displayScale)
        }
        return SystemIconNormalizer.normalize(fileTypeIcon(for: ext), size: size, displayScale: displayScale)
    }

    // MARK: - Document artwork before application icons
    private static func fileTypeIcon(for ext: String, localURL: URL? = nil) -> NSImage {
        let workspace = NSWorkspace.shared
        if let icon = FileFormatArtwork.registeredIcon(for: ext) { return icon }
        if let special = specialTypeIcon(for: ext) { return special }
        if let localURL, let icon = FileFormatArtwork.specificFileIcon(for: localURL) { return icon }
        if let type = UTType(filenameExtension: ext), !type.isDynamic,
           let appURL = workspace.urlForApplication(toOpen: type),
           !isGenericHandler(appURL: appURL, forExtension: ext) {
            return workspace.icon(forFile: appURL.path)
        }
        return FileFormatArtwork.labelled(workspace.icon(for: .data), extension: ext)
    }

    // MARK: - Special type icons (fonts, system files, databases)
    private static func specialTypeIcon(for ext: String) -> NSImage? {
        let workspace = NSWorkspace.shared
        let fontExtensions = ["otf", "ttf", "ttc", "otc", "dfont", "woff", "woff2"]
        if fontExtensions.contains(ext) {
            if let fontBookURL = workspace.urlForApplication(withBundleIdentifier: "com.apple.FontBook") {
                return workspace.icon(forFile: fontBookURL.path)
            }
            return workspace.icon(for: .font)
        }
        let configExtensions = ["plist", "entitlements", "xcconfig"]
        if configExtensions.contains(ext) {
            if let uttype = UTType(filenameExtension: ext) {
                return workspace.icon(for: uttype)
            }
        }
        let dbExtensions = ["db", "sqlite", "sqlite3", "realm"]
        if dbExtensions.contains(ext) {
            return workspace.icon(for: .database)
        }
        return nil
    }

    // MARK: - Archive Icon
    static func archiveIconAssetName(for ext: String, isEncrypted: Bool) -> String {
        if isEncrypted { return "ArchiveEncrypted" }
        let normalized = ext.lowercased()
        if normalized == "dmg" { return "DiskImageInstaller" }
        if normalized == "zip" { return "ArchiveSystem" }
        let clampFormats: Set<String> = ["7z", "rar", "cab", "arj", "lha", "lzh", "ace", "sit", "sitx"]
        if clampFormats.contains(normalized) { return "ArchiveClamp" }
        let systemFormats: Set<String> = [
            "tar", "cpio", "rpm", "deb", "pkg", "xar", "jar", "war", "ear", "aar", "apk",
            "iso", "img", "vhd", "vmdk", "wim", "swm", "squashfs", "cramfs",
        ]
        if systemFormats.contains(normalized) { return "ArchiveSystem" }
        return "ArchiveZip"
    }
    // MARK: - Render archive artwork
    @MainActor
    private static func archiveIcon(
        for ext: String,
        isEncrypted: Bool,
        size: NSSize,
        displayScale: CGFloat? = nil
    ) -> NSImage {
        let scale = displayScale ?? NSScreen.main?.backingScaleFactor ?? 2
        let key = "archive:\(ext.lowercased()):\(isEncrypted):\(size.width):\(size.height):\(scale)" as NSString
        if let cached = iconCache.object(forKey: key) { return cached }
        let assetName = archiveIconAssetName(for: ext, isEncrypted: isEncrypted)
        let base = NSImage(named: assetName) ?? NSWorkspace.shared.icon(for: .archive)
        // Registered document icons come from installed apps or macOS; never bundle third-party logos.
        let icon: NSImage
        if isEncrypted || ext.lowercased() == "dmg" {
            icon = base
        } else {
            let registered = FileFormatArtwork.registeredIcon(for: ext, excludingGenericArchive: true)
            icon = FileFormatArtwork.labelled(registered ?? base, extension: ext)
        }
        let normalized = SystemIconNormalizer.normalize(icon, size: size, displayScale: scale)
        iconCache.setObject(normalized, forKey: key, cost: iconCost(for: size))
        return normalized
    }

    // MARK: - SF Symbol to NSImage
    private static func sfSymbolIcon(_ symbolName: String, size: NSSize) -> NSImage {
        let config = NSImage.SymbolConfiguration(pointSize: size.height * 0.6, weight: .regular)
        if let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) {
            let configured = img.withSymbolConfiguration(config) ?? img
            configured.size = size
            return configured
        }
        let fallback = NSImage(systemSymbolName: "doc.questionmark", accessibilityDescription: nil) ?? NSImage()
        fallback.size = size
        return fallback
    }

    // MARK: - Generic handler check
    static func isGenericHandler(appURL: URL, forExtension ext: String) -> Bool {
        let genericBundleIDs = [
            "org.libreoffice.script",
            "com.apple.TextEdit",
            "com.apple.dt.Xcode",
        ]
        if let bundle = Bundle(url: appURL),
           let bundleID = bundle.bundleIdentifier {
            let fontExtensions = ["otf", "ttf", "ttc", "otc", "dfont", "woff", "woff2"]
            if fontExtensions.contains(ext) && genericBundleIDs.contains(bundleID) {
                return true
            }
        }
        return false
    }
}
