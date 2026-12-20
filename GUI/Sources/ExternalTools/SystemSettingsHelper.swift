// SystemSettingsHelper.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 08.04.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Deep-links into macOS System Settings → Privacy & Security.
//   Some macOS versions stop at Privacy & Security for protected settings.

import AppKit


// MARK: - SystemSettingsHelper

enum SystemSettingsHelper {

    private static let settings = Bundle(path: "/System/Applications/System Settings.app")
    private static let privacy = Bundle(path: "/System/Library/ExtensionKit/Extensions/SecurityPrivacyExtension.appex")

    // MARK: - Match the destination app even when MiMiNavigator runs in English
    static var settingsLanguages: [String] {
        let defaults = UserDefaults.standard
        let override = defaults.persistentDomain(forName: "com.apple.systempreferences")?["AppleLanguages"] as? [String]
        let global = defaults.persistentDomain(forName: UserDefaults.globalDomain)?["AppleLanguages"] as? [String]
        return override ?? global ?? Locale.preferredLanguages
    }

    // MARK: - macOS may stop at the overview instead of following the anchor
    static func privacyPath(disk: Bool, languages: [String] = settingsLanguages) -> String {
        let locales = languages.map { Locale.Language(identifier: $0) }
        let app = settings?.localizedString(forKey: "CFBundleDisplayName", value: "System Settings", table: "InfoPlist", localizations: locales)
        let pane = privacy?.localizedString(forKey: "CFBundleDisplayName", value: "Privacy & Security", table: "InfoPlist", localizations: locales)
        let fallback = disk ? "Full Disk Access" : "Files & Folders"
        let section = privacy?.localizedString(forKey: disk ? "ALL_FILES" : "FILE_ACCESS_COMBINED", value: fallback, table: nil, localizations: locales)
        return [app ?? "System Settings", pane ?? "Privacy & Security", section ?? fallback].joined(separator: " → ")
    }

    // MARK: - Offer optional access once per account and permission category
    @MainActor
    static func offerStartupAccess(_ result: StartupAccess) async {
        let disk = result.diskDenied
        let key = disk ? "startup.diskGuideShown" : "startup.folderGuideShown"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        let path = privacyPath(disk: disk)
        let choice = await ErrorAlertService.choose(
            title: "Optional access",
            message: "Some folders are inaccessible. You can continue without changing permissions. To review access for MiMiNavigator, follow this path in macOS.\n\n" + path,
            buttons: ["Continue", "Open Settings"]
        )
        guard let choice else { return }
        UserDefaults.standard.set(true, forKey: key)
        guard choice == 1 else { return }
        if disk { openFullDiskAccess() } else { openFilesAndFolders() }
    }

    // MARK: - Full Disk Access
    static func openFullDiskAccess() {
        openPrivacy("Privacy_AllFiles")
    }


    /// Accessibility — needed for some automation
    static func openAccessibility() {
        openPrivacy("Privacy_Accessibility")
    }


    /// Automation (AppleEvents) — Finder scripting
    static func openAutomation() {
        openPrivacy("Privacy_Automation")
    }


    /// Files and Folders — per-app folder grants
    static func openFilesAndFolders() {
        openPrivacy("Privacy_FilesAndFolders")
    }


    /// Developer Tools — for unsigned scripts
    static func openDeveloperTools() {
        openPrivacy("Privacy_DevTools")
    }


    // MARK: - Private

    private static func openPrivacy(_ anchor: String) {
        // Keep anchors independent of the system language.
        let urlStr = "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(anchor)"
        if let url = URL(string: urlStr) {
            log.info("[SystemSettings] opening \(anchor)")
            if !NSWorkspace.shared.open(url) {
                log.warning("[SystemSettings] cannot open \(anchor), trying legacy URL")
                if let fallback = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
                    NSWorkspace.shared.open(fallback)
                }
            }
        } else {
            log.error("[SystemSettings] bad URL for anchor=\(anchor)")
        }
    }
}
