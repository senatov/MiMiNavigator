//
//  AppBuildInfo.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 13.03.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//  Description: Build info toolbar item and version string helpers.
//               Extracted from MiMiNavigatorApp.swift.

import SwiftUI

// MARK: - AppBuildInfo
/// Provides the build-info toolbar badge and version Text helpers.
/// Used by MiMiNavigatorApp to avoid polluting the @main App struct.
enum AppBuildInfo {

    // MARK: - Centered Toolbar Item
    @MainActor
    static func toolBarItem() -> ToolbarItem<(), some View> {
        ToolbarItem(placement: .principal) {
            BuildInfoToolbarCluster(buildStamp: versionString(), displayDate: releaseDateString())
        }
    }

    // MARK: - Toolbar Badge
    @MainActor
    static func toolbarBadge() -> some View {
        DevBuildBadge(buildStamp: versionString(), displayDate: releaseDateString())
    }

    // MARK: - versionText
    /// Version Text read from curr_version.asc bundle resource, falls back to plist keys.
    static func versionText() -> Text {
        Text(versionString())
    }

    // MARK: - Version String

    static func versionString() -> String {
        if let url = Bundle.main.url(forResource: "curr_version", withExtension: "asc"),
           let raw = try? String(contentsOf: url, encoding: .utf8)
        {
            return raw.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        switch (short, build) {
        case let (s?, b?): return "v\(s) (\(b))"
        case let (s?, nil): return "v\(s)"
        case let (nil, b?): return "build \(b)"
        default:
            log.error("failed to load version")
            return "MiMi Navigator — cannot determine version"
        }
    }

    // MARK: - Release Date
    static func releaseDateString() -> String {
        if let url = Bundle.main.url(forResource: "release_date", withExtension: "asc"),
           let raw = try? String(contentsOf: url, encoding: .utf8)
        {
            let date = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !date.isEmpty { return date }
        }
        return String(versionString().prefix(10))
    }
}

// MARK: - Build Info Toolbar Cluster
private struct BuildInfoToolbarCluster: View {
    let buildStamp: String
    let displayDate: String
    @State private var store = ToolbarStore.shared
    @State private var prefs = UserPreferences.shared
    private var showMemory: Bool { store.visibleIDs.contains(.memory) }
    private var showThreads: Bool { store.visibleIDs.contains(.threads) }
    private var memoryInterval: TimeInterval { prefs.snapshot.toolbarMemoryGraphInterval ?? 5 }
    private var threadsInterval: TimeInterval { prefs.snapshot.toolbarThreadsGraphInterval ?? 10 }
    // MARK: - Body
    var body: some View {
        HStack(spacing: 6) {
            if showMemory || showThreads {
                ResourceMonitorToolbarItem(
                    showMemory: showMemory,
                    showThreads: showThreads,
                    memoryInterval: memoryInterval,
                    threadsInterval: threadsInterval
                )
            }
            DevBuildBadge(buildStamp: buildStamp, displayDate: displayDate)
        }
        .fixedSize()
    }
}

// MARK: - DevBuildBadge

private struct DevBuildBadge: View {
    let buildStamp: String
    let displayDate: String
    // MARK: - Body
    var body: some View {
        badgeLabel
    }

    private var badgeLabel: some View {
        HStack(spacing: 8) {
            DevBuildCatMedallion()
            Text("Pre-Release")
                .font(.system(size: 10, weight: .medium, design: .default))
                .tracking(0.5)
                .foregroundStyle(Color.primary.opacity(0.90))
            Text(displayDate)
                .font(.system(size: 9, weight: .regular, design: .default))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.leading, 6)
        .padding(.trailing, 9)
        .frame(height: TopToolbarMetrics.height)
        .background { TopToolbarSurface() }
        .contentShape(RoundedRectangle(cornerRadius: TopToolbarMetrics.cornerRadius, style: .continuous))
        .help("Release date: \(displayDate). Build: \(buildStamp)")
    }
}

// MARK: - DevBuildCatMedallion

private struct DevBuildCatMedallion: View {
    // MARK: - Body

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(.ultraThickMaterial)
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white, Color.white.opacity(0.92), Color.blue.opacity(0.035)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Text("🐈")
                .font(.system(size: 15))
                .fixedSize()
                .offset(y: -0.5)
        }
        .frame(width: 24, height: 24)
        .overlay {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white, Color.blue.opacity(0.22), Color.black.opacity(0.10)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        }
        .overlay(alignment: .top) {
            Capsule()
                .fill(Color.white.opacity(0.75))
                .frame(width: 15, height: 0.75)
                .padding(.top, 1.5)
        }
        .compositingGroup()
        .shadow(color: Color.black.opacity(0.14), radius: 1.75, x: 0, y: 1.25)
    }
}
