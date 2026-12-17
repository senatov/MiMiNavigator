// UpdateView.swift
// MiMiNavigator
//
// Copyright © 2024-2026 Senatov. All rights reserved.
// Description: Update available dialog — shows release notes and download options.

import SwiftUI

// MARK: - UpdateView
struct UpdateView: View {
    @ObservedObject var checker = UpdateChecker.shared
    
    var body: some View {
        VStack(spacing: 0) {
            headerSection
            Divider()
            
            if checker.isChecking {
                checkingSection
            } else if let error = checker.error {
                errorSection(error)
            } else if checker.updateAvailable, let release = checker.latestRelease {
                updateAvailableSection(release)
            } else {
                upToDateSection
            }
            
            Divider()
            buttonSection
        }
        .frame(width: 480, height: 400)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Header
    private var headerSection: some View {
        HStack(spacing: 12) {
            DialogGlassIcon(systemName: "arrow.down.circle.fill", tint: .accentColor, diameter: 52)
            
            VStack(alignment: .leading, spacing: 2) {
                Text("Software Update")
                    .font(.headline)
                Text("Current version: \(checker.currentVersion)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(20)
    }
    
    // MARK: - Checking
    private var checkingSection: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.2)
            Text("Checking for updates...")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Error
    private func errorSection(_ error: String) -> some View {
        VStack(spacing: 12) {
            DialogGlassIcon(systemName: "exclamationmark.triangle.fill", tint: .orange, diameter: 56)
            Text(checker.updateAvailable ? "Update installation cancelled" : "Could not check for updates")
                .font(.headline)
            Text(error)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    // MARK: - Up to Date
    private var upToDateSection: some View {
        VStack(spacing: 12) {
            DialogGlassIcon(systemName: "checkmark.circle.fill", tint: .green)
            Text("MiMiNavigator is up to date")
                .font(.headline)
            Text("Version \(checker.currentVersion) is the latest version.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Update Available
    private func updateAvailableSection(_ release: GitHubRelease) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "gift.fill")
                    .foregroundStyle(.accent)
                Text(updateTitle(for: release))
                    .font(.system(size: 14, weight: .medium))
                Spacer()
                if let asset = checker.downloadAsset {
                    Text(formatSize(asset.size))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal)
            .padding(.top, 8)
            
            Text("Release Notes:")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal)

            if checker.isInstalling, let status = checker.installStatus {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(status)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal)
            }
            
            ScrollView {
                Text(release.body.isEmpty ? "No release notes." : release.body)
                    .font(.system(size: 12))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .frame(maxHeight: .infinity)
    }
    
    private func formatSize(_ bytes: Int) -> String {
        let mb = Double(bytes) / 1_048_576
        return String(format: "%.1f MB", mb)
    }
    private func updateTitle(for release: GitHubRelease) -> String {
        switch checker.availabilityReason {
            case .replacedAsset, .newerSameVersionBuild:
                return "A newer build of version \(release.tagName) is available!"
            default:
                return "Version \(release.tagName) is available!"
        }
    }

    // MARK: - Buttons
    private var buttonSection: some View {
        HStack(spacing: 12) {
            if checker.updateAvailable {
                DownToolbarButtonView(title: "GitHub", systemImage: "safari") {
                    checker.openReleasePage()
                }
                
                Spacer()
                
                if !checker.isInstalling {
                    DownToolbarButtonView(title: "Not Now", systemImage: "clock") {
                        UpdateCoordinator.shared.close()
                    }
                    .keyboardShortcut(.cancelAction)
                    .help("Ask again next time MiMiNavigator starts")
                }
                DownToolbarButtonView(title: checker.isInstalling ? "Installing..." : "Install Update", systemImage: "arrow.down.app") {
                    UpdateCoordinator.shared.installLatest()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(checker.isInstalling || checker.dmgAsset == nil)
            } else {
                Spacer()
                
                DownToolbarButtonView(title: "Check Again", systemImage: "arrow.clockwise") {
                    UpdateCoordinator.shared.refresh()
                }
                .disabled(checker.isChecking)
                
                DownToolbarButtonView(title: "Close", systemImage: "xmark") {
                    UpdateCoordinator.shared.close()
                }
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(16)
    }
}

// MARK: - Preview
#Preview {
    UpdateView()
}
