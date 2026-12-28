// GitStatusBadge.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Compact semantic badge for read-only Git file state.

import SwiftUI

// MARK: - Git Status Badge
struct GitStatusBadge: View {
    let state: GitFileState
    var isRepositoryRoot = false
    var isDirectory = false

    var body: some View {
        HStack(spacing: 2) {
            if isRepositoryRoot {
                Image(systemName: "arrow.triangle.branch")
            }
            if !isRepositoryRoot || state != .clean {
                Text(state.badge)
            }
        }
            .font(.system(size: 9.5, weight: isDirectory ? .bold : .medium, design: .default))
            .foregroundStyle(isDirectory ? Color.white : tint)
            .frame(minWidth: 14, minHeight: 13)
            .background {
                let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
                if isDirectory {
                    Color.clear
                        .glassEffect(.regular.tint(directoryTint), in: shape)
                        // Keep status colors visible when inactive windows desaturate glass.
                        .overlay {
                            shape.fill(LinearGradient(
                                colors: [directoryTint.opacity(0.68), directoryTint, directoryTint.opacity(0.92)],
                                startPoint: .top, endPoint: .bottom
                            ))
                        }
                        .overlay {
                            shape.strokeBorder(
                                LinearGradient(colors: [.white.opacity(0.65), .clear, .black.opacity(0.3)],
                                               startPoint: .top, endPoint: .bottom),
                                lineWidth: 0.8
                            )
                        }
                        .shadow(color: directoryTint.opacity(0.35), radius: 0.7, y: 0.7)
                } else {
                    shape.fill(tint.opacity(0.09))
                        .overlay { shape.strokeBorder(tint.opacity(0.28), lineWidth: 0.6) }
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
