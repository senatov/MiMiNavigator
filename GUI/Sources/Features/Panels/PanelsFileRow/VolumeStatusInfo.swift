// VolumeStatusInfo.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 06.05.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Compact mounted volume capacity and filesystem labels.

import Foundation

// MARK: - Volume Status Info
enum VolumeStatusInfo {

    // MARK: - Capacity
    struct Capacity: Equatable, Sendable {
        let label: String
        let systemImage: String
        var usedFraction: Double? = nil
    }

    // MARK: - Panel Status
    static func panelStatus(for url: URL) -> Capacity? {
        guard url.isFileURL, !AppState.isAppManagedNetworkMountPath(url) else { return nil }
        if let volumeStatus = capacity(for: url) { return volumeStatus }
        guard let free = availableCapacity(for: url) else { return nil }
        return Capacity(label: "\(formatBytes(free)) free", systemImage: "internaldrive")
    }

    // MARK: - Remote Capacity
    /// Status label for provider-based remote panels (SFTP statvfs and similar).
    static func remoteCapacity(freeBytes: Int64, totalBytes: Int64?) -> Capacity {
        let freeText = "\(formatBytes(freeBytes)) free"
        let label = totalBytes.map { "\(freeText) / \(formatBytes($0))" } ?? freeText
        let usedFraction = totalBytes.flatMap { total in
            total > 0 ? 1 - min(1, Double(freeBytes) / Double(total)) : nil
        }
        return Capacity(label: label, systemImage: "network", usedFraction: usedFraction)
    }

    // MARK: - Capacity Info
    static func capacity(for url: URL) -> Capacity? {
        guard !AppState.isAppManagedNetworkMountPath(url) else { return nil }
        guard let volumeURL = mountedVolumeRoot(for: url) else { return nil }
        return details(forMountedVolume: volumeURL)
    }

    // MARK: - Mounted Volume Details
    static func details(forMountedVolume volumeURL: URL, usePhysicalFreeSpace: Bool = false) -> Capacity? {
        let free = usePhysicalFreeSpace ? physicalFreeSpace(for: volumeURL) : availableCapacity(for: volumeURL)
        guard let free else { return nil }
        let freeText = "\(formatBytes(free)) free"
        let total = totalCapacity(for: volumeURL)
        let totalText = total.map(formatBytes)
        let formatText = filesystemFormat(for: volumeURL)
        let label = [freeText, totalText].compactMap { $0 }.joined(separator: " / ")
            + formatText.map { ", \($0)" }.orEmpty
        let usedFraction = total.map { 1 - min(1, Double(free) / Double($0)) }
        return Capacity(label: label, systemImage: deviceSymbol(for: volumeURL), usedFraction: usedFraction)
    }

    // MARK: - Mounted Volume Root
    static func mountedVolumeRoot(for url: URL) -> URL? {
        guard url.isFileURL else { return nil }
        if let volumeURL = resourceVolumeURL(for: url), AppState.isMountedVolumeRootPath(volumeURL.path) {
            return volumeURL
        }
        return derivedMountedVolumeRoot(for: url)
    }

    // MARK: - Resource Volume URL
    private static func resourceVolumeURL(for url: URL) -> URL? {
        var value: AnyObject?
        guard (try? (url as NSURL).getResourceValue(&value, forKey: URLResourceKey.volumeURLKey)) != nil else { return nil }
        return value as? URL
    }

    // MARK: - Available Capacity
    /// Prefers physical free space (.volumeAvailableCapacityKey — matches df and the system).
    /// Falls back to the purgeable-inclusive important-usage key only when the physical
    /// key is unavailable, then to physicalFreeSpace.
    static func availableCapacity(for url: URL) -> Int64? {
        if let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityKey]),
           let capacity = values.volumeAvailableCapacity,
           capacity >= 0
        {
            return Int64(capacity)
        }
        if let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let capacity = values.volumeAvailableCapacityForImportantUsage,
           capacity > 0
        {
            return capacity
        }
        return physicalFreeSpace(for: url)
    }

    // MARK: - Physical Free Space
    private static func physicalFreeSpace(for url: URL) -> Int64? {
        if let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityKey]),
           let capacity = values.volumeAvailableCapacity,
           capacity >= 0
        {
            return Int64(capacity)
        }
        return fileSystemCapacity(for: url, key: .systemFreeSize)
    }

    // MARK: - Total Capacity
    static func totalCapacity(for url: URL) -> Int64? {
        if let values = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey]),
           let capacity = values.volumeTotalCapacity,
           capacity > 0
        {
            return Int64(capacity)
        }
        return fileSystemCapacity(for: url, key: .systemSize)
    }

    // MARK: - Filesystem Format
    static func filesystemFormat(for url: URL) -> String? {
        guard
            let values = try? url.resourceValues(forKeys: [.volumeLocalizedFormatDescriptionKey]),
            let raw = values.volumeLocalizedFormatDescription?.trimmingCharacters(in: .whitespacesAndNewlines),
            !raw.isEmpty
        else {
            return nil
        }
        return compactFormatName(raw)
    }

    // MARK: - Device Symbol
    static func deviceSymbol(for url: URL) -> String {
        let keys: Set<URLResourceKey> = [
            .volumeIsEjectableKey,
            .volumeIsInternalKey,
            .volumeIsRemovableKey,
            .volumeLocalizedFormatDescriptionKey,
            .volumeLocalizedNameKey,
            .volumeNameKey,
        ]
        let values = try? url.resourceValues(forKeys: keys)
        let hint = [
            values?.volumeLocalizedName,
            values?.volumeName,
            values?.volumeLocalizedFormatDescription,
            url.lastPathComponent,
        ]
        .compactMap { $0 }
        .joined(separator: " ")
        .lowercased()
        if hint.contains("cd") || hint.contains("dvd") || hint.contains("blu-ray") { return "opticaldiscdrive" }
        if hint.contains("sd") || hint.contains("card") { return "sdcard" }
        if hint.contains("ssd") || hint.contains("flash") { return "externaldrive.fill" }
        if values?.volumeIsInternal == true { return "internaldrive" }
        if values?.volumeIsEjectable == true || values?.volumeIsRemovable == true { return "externaldrive.fill" }
        return "externaldrive"
    }

    // MARK: - File System Capacity
    private static func fileSystemCapacity(for url: URL, key: FileAttributeKey) -> Int64? {
        guard
            let attrs = try? FileManager.default.attributesOfFileSystem(forPath: url.path),
            let number = attrs[key] as? NSNumber,
            number.int64Value > 0 || (key == .systemFreeSize && number.int64Value == 0)
        else {
            return nil
        }
        return number.int64Value
    }

    // MARK: - Format Bytes
    private static func formatBytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }

    // MARK: - Compact Format Name
    private static func compactFormatName(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower.contains("ntfs") { return "NTFS" }
        if lower.contains("exfat") { return "ExFAT" }
        if lower.contains("fat32") { return "FAT32" }
        if lower.contains("apfs") { return "APFS" }
        if lower.contains("mac os extended") { return "HFS+" }
        return raw
    }

    // MARK: - Derived Mounted Volume Root
    private static func derivedMountedVolumeRoot(for url: URL) -> URL? {
        let components = NSString(string: url.path).standardizingPath.split(separator: "/")
        guard components.count >= 2, components[0] == "Volumes" else { return nil }
        let volumePath = "/Volumes/" + components[1]
        return URL(fileURLWithPath: volumePath, isDirectory: true)
    }
}

// MARK: - Optional String Glue
private extension Optional where Wrapped == String {
    var orEmpty: String {
        self ?? ""
    }
}
