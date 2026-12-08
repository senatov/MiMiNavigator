// DefaultMimiHomeInstaller.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 13.06.2026.
// Description: Installs missing ~/.mimi configuration files from bundled defaults.

import Foundation

// MARK: - Default Mimi Home Installer
enum DefaultMimiHomeInstaller {
    private static let fileNames = [
        "archive_prefs.json",
        "column_layout.json",
        "defaults.json",
        "preferences.json",
        "progress_appearance.json"
    ]

    // MARK: - Install Missing Files
    static func installMissingFiles(
        from bundleURL: URL? = Bundle.main.url(forResource: "DefaultMimiHome", withExtension: "bundle"),
        to targetDirectory: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".mimi", isDirectory: true),
        defaults: UserDefaults = .standard
    ) {
        let fileManager = FileManager.default
        guard let bundleURL else {
            log.warning("[Defaults] DefaultMimiHome.bundle is missing")
            return
        }
        let sourceDirectory = bundleURL.appendingPathComponent(".mimi", isDirectory: true)
        do {
            try fileManager.createDirectory(at: targetDirectory, withIntermediateDirectories: true)
            if !fileManager.fileExists(atPath: targetDirectory.appendingPathComponent("preferences.json").path),
                !fileManager.fileExists(atPath: targetDirectory.appendingPathComponent("defaults.json").path)
            {
                try seedSystemDefaults(from: bundleURL, defaults: defaults)
            }
            for fileName in fileNames {
                let targetURL = targetDirectory.appendingPathComponent(fileName)
                guard !fileManager.fileExists(atPath: targetURL.path) else { continue }
                let sourceURL = sourceDirectory.appendingPathComponent(fileName)
                guard fileManager.fileExists(atPath: sourceURL.path) else {
                    log.warning("[Defaults] bundled file is missing: \(fileName)")
                    continue
                }
                try fileManager.copyItem(at: sourceURL, to: targetURL)
                log.info("[Defaults] installed ~/.mimi/\(fileName)")
            }
        } catch {
            log.error("[Defaults] failed to install bundled configuration: \(error.localizedDescription)")
        }
    }

    // MARK: - Seed System Defaults
    private static func seedSystemDefaults(from bundleURL: URL, defaults: UserDefaults) throws {
        let url = bundleURL.appendingPathComponent("SettingsDefaults.plist")
        let data = try Data(contentsOf: url)
        let values = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] ?? [:]
        for (key, value) in values where defaults.object(forKey: key) == nil {
            defaults.set(value, forKey: key)
        }
    }
}
