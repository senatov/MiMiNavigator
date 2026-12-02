// TableHeaderStyle.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 27.01.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Visual styling constants for column headers.

import SwiftUI

// MARK: - TableHeaderStyle
enum TableHeaderStyle {
    static let height: CGFloat = 28
    @MainActor static var showsColumnHeaders: Bool {
        UserPreferences.shared.snapshot.panelSortPresentation != .menu
    }

    @MainActor static var visibleHeight: CGFloat { showsColumnHeaders ? height : 0 }

    /// Compensates for the system font descender so visible glyphs are optically centered.
    static let contentVerticalOffset: CGFloat = 1
    /// Standard black for inactive column titles
    static let color = Color(nsColor: .labelColor)
    static let sortActiveWeight: Font.Weight = .semibold
    /// No background highlight for active sort column
    static let backgroundColor = Color(nsColor: .controlBackgroundColor)
}
