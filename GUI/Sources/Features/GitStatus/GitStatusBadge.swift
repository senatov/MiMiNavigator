// GitStatusBadge.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Compact semantic badge for read-only Git file state.

import SwiftUI

// MARK: - Git Status Badge
struct GitStatusBadge: View {
    @Environment(\.colorScheme) private var colorScheme
    let state: GitFileState
    var isRepositoryRoot = false
    var isDirectory = false

    var body: some View {
        let color = isDirectory && colorScheme == .light ? directoryTint : tint
        HStack(spacing: 2) {
            if isRepositoryRoot {
                Image(systemName: "arrow.triangle.branch")
            }
            if !isRepositoryRoot || state != .clean {
                Text(state.badge)
            }
        }
            .font(.system(size: 9.5, weight: isDirectory ? .semibold : .medium, design: .default))
            .foregroundStyle(color)
            .frame(minWidth: 14, minHeight: 13)
            .background {
                let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
                shape.fill(color.opacity(isDirectory ? 0.035 : 0.09))
                    .overlay {
                        shape.strokeBorder(color.opacity(isDirectory ? 0.14 : 0.28), lineWidth: 0.6)
                    }
            }
            .help("Git: \(state.title)")
            .accessibilityLabel("Git status: \(state.title)")
    }

    // MARK: - Directory Tint
    private var directoryTint: Color {
        switch state {
            case .clean: return Color(nsColor: #colorLiteral(red: 0.07, green: 0.48, blue: 0.25, alpha: 1))
            case .modified: return Color(nsColor: #colorLiteral(red: 0.78, green: 0.36, blue: 0.02, alpha: 1))
            case .untracked: return Color(nsColor: #colorLiteral(red: 0.04, green: 0.54, blue: 0.31, alpha: 1))
            case .ignored: return Color(nsColor: #colorLiteral(red: 0.35, green: 0.38, blue: 0.43, alpha: 1))
            case .conflicted: return Color(nsColor: .systemRed)
        }
    }

    // MARK: - File Tint
    private var tint: Color {
        switch state {
            case .clean: return Color(nsColor: .systemGreen)
            case .modified: return Color(nsColor: .systemOrange)
            case .untracked: return Color(nsColor: .systemGreen)
            case .ignored: return Color(nsColor: .secondaryLabelColor)
            case .conflicted: return Color(nsColor: .systemRed)
        }
    }
}
