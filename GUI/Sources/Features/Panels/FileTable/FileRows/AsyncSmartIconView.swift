//
//  AsyncSmartIconView.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 29.03.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//

import AppKit
import FileModelKit
import SwiftUI

// MARK: - Async icon loader
struct AsyncSmartIconView: View {
    // MARK: - Icon Request
    private struct IconKey: Equatable {
        let url: URL
        let size: CGFloat
        let scale: CGFloat
    }
    @Environment(\.displayScale) private var displayScale
    let file: CustomFile
    var iconSize: CGFloat = DesignTokens.Row.iconSize
    @State private var icon: NSImage?
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if let icon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                } else {
                    Image(systemName: file.isDirectory ? "folder.fill" : "doc")
                        .symbolRenderingMode(.hierarchical)
                }
            }
            // Lock overlay for restricted/read-only directories
            if file.isDirectory && file.securityState != .normal {
                lockOverlay
            }
        }
        .task(id: IconKey(url: file.urlValue, size: iconSize, scale: displayScale)) {
            icon = nil
            guard let initial = await SmartIconService.rowIcon(for: file, size: iconSize, displayScale: displayScale), !Task.isCancelled else { return }
            icon = initial
            let url = file.urlValue
            let isDirectory = file.isDirectory
            guard IconContentInspection.needsInspection(url: url, isDirectory: isDirectory) else { return }
            let content = await Task.detached(priority: .utility) {
                IconContentInspection.inspect(url: url, isDirectory: isDirectory)
            }.value
            guard !Task.isCancelled, content.isEncrypted || content.kind != .unknown else { return }
            icon = SmartIconService.icon(for: file, content: content, size: iconSize, displayScale: displayScale)
        }
    }

    /// Lock badge for restricted directories (read-only, system protected, etc.)
    @ViewBuilder
    private var lockOverlay: some View {
        Image(systemName: lockSymbol)
            .font(.system(size: 8, weight: .medium))
            .foregroundStyle(lockColor)
            .background(
                Circle()
                    .fill(.background.opacity(0.85))
                    .frame(width: 11, height: 11)
            )
            .offset(x: 2, y: 2)
            .help(lockTooltip)
    }

    private var lockSymbol: String {
        switch file.securityState {
            case .restricted: return "lock.fill"
            case .systemProtected: return "lock.shield.fill"
            case .immutable: return "lock.doc.fill"
            case .brokenSymlink: return "exclamationmark.triangle.fill"
            case .specialDevice: return "cpu.fill"
            case .normal: return ""
        }
    }

    private var lockColor: Color {
        switch file.securityState {
            case .restricted: return .orange
            case .systemProtected: return .red
            case .immutable: return .purple
            case .brokenSymlink: return .yellow
            case .specialDevice: return .gray
            case .normal: return .clear
        }
    }

    private var lockTooltip: String {
        switch file.securityState {
            case .restricted: return "Read-only (no write access)"
            case .systemProtected: return "System protected directory"
            case .immutable: return "Immutable (locked file)"
            case .brokenSymlink: return "Broken symbolic link"
            case .specialDevice: return "Special device"
            case .normal: return ""
        }
    }
}
