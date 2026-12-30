//
//  ColorTheme.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 13.03.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//  Description: ColorTheme model and built-in presets (Default, Warm, Midnight, Solarized).
//               Extracted from SettingsColorsPane.swift for single-responsibility.

import AppKit
import SwiftUI

// MARK: - ColorTheme

struct ColorTheme: Identifiable, Equatable {
    let id: String
    let name: String
    // Panel
    var panelBackground: Color
    var panelText: Color
    var dirNameColor: Color
    var fileNameColor: Color
    var symlinkColor: Color
    // Selection
    var selectionActive: Color
    var selectionInactive: Color
    var selectionBorder: Color
    var selectionLineWidth: CGFloat
    var inactiveCursorBorder: Color? = nil
    // UI chrome
    var separatorColor: Color
    var dialogBase: Color
    var dialogStripe: Color
    var accentColor: Color
    /// Background of floating dialog windows (Find Files, Settings, etc.)
    var dialogBackground: Color
    // Special file states
    var hiddenFileColor: Color
    var markedFileColor: Color
    var parentEntryColor: Color
    var archivePathColor: Color
    var markedCountColor: Color
    // Column accent colors
    var columnNameColor: Color
    var columnSizeColor: Color
    var columnKindColor: Color
    var columnDateColor: Color
    var columnPermissionsColor: Color
    var columnOwnerColor: Color
    var columnGroupColor: Color
    var columnChildCountColor: Color
    var columnDividerColor: Color
    // Panel divider
    var dividerNormalColor: Color
    var dividerActiveColor: Color
    // Panel border
    var panelBorderActive: Color
    var panelBorderInactive: Color
    var panelBorderWidth: CGFloat
    /// Zebra stripe base for active panel
    var warmWhite: Color
    // Zebra stripe colors (active panel: warm aged-paper, inactive: neutral near-white)
    var zebraActiveEven: Color
    var zebraActiveOdd: Color
    var zebraInactiveEven: Color
    var zebraInactiveOdd: Color
    /// Filter bar active highlight
    var filterActiveColor: Color
    // BreadCrumb bar
    var breadcrumbTextActive: Color // path text — active panel
    var breadcrumbTextInactive: Color // path text — inactive panel
    var breadcrumbBgActive: Color // bar background — active panel
    var breadcrumbBgInactive: Color // bar background — inactive panel
    var breadcrumbFontSize: CGFloat // e.g. 14
    var breadcrumbVariableColor: Color
    // Dark variants (nil = same as light)
    var panelBackgroundDark: Color?
    var panelTextDark: Color?
    var dirNameColorDark: Color?
    var selectionActiveDark: Color?
}

// MARK: - Built-in Presets

extension ColorTheme {
    // MARK: - defaultTheme

    /// Default appearance for new installations and reset actions.
    static let defaultTheme = ColorTheme(
        id: "default",
        name: "Default",
        panelBackground: Color(nsColor: .controlBackgroundColor),
        panelText: Color.primary,
        dirNameColor: Color.primary,
        fileNameColor: Color.primary,
        symlinkColor: Color(#colorLiteral(red: 0.098, green: 0.376, blue: 0.294, alpha: 1)),
        selectionActive: Color(#colorLiteral(red: 0.866667, green: 0.866667, blue: 0.945098, alpha: 1)),
        selectionInactive: Color(#colorLiteral(red: 0.996078, green: 1.000000, blue: 1.000000, alpha: 1)),
        selectionBorder: Color(#colorLiteral(red: 0.518, green: 0.510, blue: 1.000, alpha: 1)),
        selectionLineWidth: 0.5,
        separatorColor: Color(nsColor: .separatorColor),
        dialogBase: Color(#colorLiteral(red: 0.937255, green: 0.937255, blue: 0.937255, alpha: 1)),
        dialogStripe: Color(#colorLiteral(red: 0.905882, green: 0.905882, blue: 0.905882, alpha: 1)),
        accentColor: Color(#colorLiteral(red: 0.000, green: 0.588, blue: 1.000, alpha: 1)),
        dialogBackground: Color(#colorLiteral(red: 0.937255, green: 0.937255, blue: 0.937255, alpha: 1)),
        hiddenFileColor: Color(#colorLiteral(red: 0.38, green: 0.38, blue: 0.38, alpha: 1)),
        markedFileColor: Color(#colorLiteral(red: 0.45, green: 0.0, blue: 0.0, alpha: 1)),
        parentEntryColor: Color(#colorLiteral(red: 0.48, green: 0.14, blue: 0.54, alpha: 1)),
        archivePathColor: Color(#colorLiteral(red: 0.1, green: 0.1, blue: 0.55, alpha: 1)),
        markedCountColor: Color(#colorLiteral(red: 0.7, green: 0.0, blue: 0.0, alpha: 1)),
        columnNameColor: Color(#colorLiteral(red: 0.05, green: 0.10, blue: 0.30, alpha: 1)),
        columnSizeColor: Color(#colorLiteral(red: 0.50, green: 0.05, blue: 0.18, alpha: 1)),
        columnKindColor: Color(#colorLiteral(red: 0.28, green: 0.14, blue: 0.05, alpha: 1)),
        columnDateColor: Color(#colorLiteral(red: 0.05, green: 0.28, blue: 0.10, alpha: 1)),
        columnPermissionsColor: Color(#colorLiteral(red: 0.22, green: 0.22, blue: 0.40, alpha: 1)),
        columnOwnerColor: Color(#colorLiteral(red: 0.20, green: 0.30, blue: 0.20, alpha: 1)),
        columnGroupColor: Color(#colorLiteral(red: 0.28, green: 0.20, blue: 0.30, alpha: 1)),
        columnChildCountColor: Color(#colorLiteral(red: 0.30, green: 0.20, blue: 0.10, alpha: 1)),
        columnDividerColor: Color(#colorLiteral(red: 0.18, green: 0.23, blue: 0.32, alpha: 1)),
        dividerNormalColor: Color(#colorLiteral(red: 0.878431, green: 0.643137, blue: 0.101961, alpha: 1)),
        dividerActiveColor: Color(#colorLiteral(red: 1.000000, green: 0.149020, blue: 0.000000, alpha: 1)),
        panelBorderActive: Color(#colorLiteral(red: 0.000, green: 0.588, blue: 1.000, alpha: 1)),
        panelBorderInactive: Color(#colorLiteral(red: 0.45, green: 0.45, blue: 0.50, alpha: 0.38)),
        panelBorderWidth: 0.5,
        warmWhite: Color(#colorLiteral(red: 0.97, green: 0.97, blue: 0.95, alpha: 0.91)),
        zebraActiveEven: Color(#colorLiteral(red: 0.984314, green: 0.976471, blue: 0.964706, alpha: 1)),
        zebraActiveOdd: Color(#colorLiteral(red: 0.933, green: 0.925, blue: 0.894, alpha: 1)),
        zebraInactiveEven: Color(#colorLiteral(red: 0.985, green: 0.985, blue: 0.985, alpha: 1)),
        zebraInactiveOdd: Color(#colorLiteral(red: 0.93, green: 0.93, blue: 0.925, alpha: 1)),
        filterActiveColor: Color(#colorLiteral(red: 0.25, green: 0.55, blue: 1.0, alpha: 0.8)),
        breadcrumbTextActive: Color(#colorLiteral(red: 0.051, green: 0.063, blue: 0.871, alpha: 1)),
        breadcrumbTextInactive: Color(#colorLiteral(red: 0.349, green: 0.376, blue: 0.478, alpha: 1)),
        breadcrumbBgActive: Color(#colorLiteral(red: 0.980392, green: 0.976471, blue: 0.870588, alpha: 1)),
        breadcrumbBgInactive: Color(nsColor: .windowBackgroundColor),
        breadcrumbFontSize: 13,
        breadcrumbVariableColor: Color(#colorLiteral(red: 0.32, green: 0.02, blue: 0.08, alpha: 1)),
        panelBackgroundDark: Color(nsColor: .windowBackgroundColor),
        panelTextDark: Color.primary,
        dirNameColorDark: Color.primary,
        selectionActiveDark: Color(nsColor: .selectedContentBackgroundColor)
    )

    // MARK: - warmTheme

    /// Warm — amber/cream tones like ForkLift's warm mode
    static let warmTheme = ColorTheme(
        id: "warm",
        name: "Warm",
        panelBackground: Color(#colorLiteral(red: 0.988235, green: 0.972549, blue: 0.941176, alpha: 1)),
        panelText: Color(#colorLiteral(red: 0.156863, green: 0.137255, blue: 0.109804, alpha: 1)),
        dirNameColor: Color(#colorLiteral(red: 0.313725, green: 0.235294, blue: 0.078431, alpha: 1)),
        fileNameColor: Color(#colorLiteral(red: 0.156863, green: 0.137255, blue: 0.109804, alpha: 1)),
        symlinkColor: Color(#colorLiteral(red: 0.705882, green: 0.392157, blue: 0.078431, alpha: 1)),
        selectionActive: Color(#colorLiteral(red: 1.000000, green: 0.784314, blue: 0.392157, alpha: 1)),
        selectionInactive: Color(#colorLiteral(red: 0.980392, green: 0.921569, blue: 0.784314, alpha: 1)),
        selectionBorder: Color(#colorLiteral(red: 0.823529, green: 0.588235, blue: 0.235294, alpha: 0.5)),
        selectionLineWidth: 2.0,
        separatorColor: Color(#colorLiteral(red: 0.784314, green: 0.725490, blue: 0.627451, alpha: 1)),
        dialogBase: Color(#colorLiteral(red: 0.980392, green: 0.960784, blue: 0.921569, alpha: 1)),
        dialogStripe: Color(#colorLiteral(red: 0.960784, green: 0.933333, blue: 0.878431, alpha: 1)),
        accentColor: Color(#colorLiteral(red: 0.823529, green: 0.549020, blue: 0.156863, alpha: 1)),
        dialogBackground: Color(#colorLiteral(red: 0.988235, green: 0.972549, blue: 0.941176, alpha: 0.92)),
        hiddenFileColor: Color(#colorLiteral(red: 0.55, green: 0.48, blue: 0.38, alpha: 1)),
        markedFileColor: Color(#colorLiteral(red: 0.60, green: 0.15, blue: 0.0, alpha: 1)),
        parentEntryColor: Color(#colorLiteral(red: 0.50, green: 0.35, blue: 0.10, alpha: 1)),
        archivePathColor: Color(#colorLiteral(red: 0.40, green: 0.25, blue: 0.05, alpha: 1)),
        markedCountColor: Color(#colorLiteral(red: 0.70, green: 0.20, blue: 0.0, alpha: 1)),
        columnNameColor: Color(#colorLiteral(red: 0.35, green: 0.25, blue: 0.10, alpha: 1)),
        columnSizeColor: Color(#colorLiteral(red: 0.55, green: 0.25, blue: 0.10, alpha: 1)),
        columnKindColor: Color(#colorLiteral(red: 0.40, green: 0.28, blue: 0.12, alpha: 1)),
        columnDateColor: Color(#colorLiteral(red: 0.30, green: 0.38, blue: 0.12, alpha: 1)),
        columnPermissionsColor: Color(#colorLiteral(red: 0.48, green: 0.38, blue: 0.20, alpha: 1)),
        columnOwnerColor: Color(#colorLiteral(red: 0.40, green: 0.42, blue: 0.20, alpha: 1)),
        columnGroupColor: Color(#colorLiteral(red: 0.45, green: 0.30, blue: 0.25, alpha: 1)),
        columnChildCountColor: Color(#colorLiteral(red: 0.50, green: 0.30, blue: 0.15, alpha: 1)),
        columnDividerColor: Color(#colorLiteral(red: 0.38, green: 0.34, blue: 0.27, alpha: 1)),
        dividerNormalColor: Color(#colorLiteral(red: 0.60, green: 0.55, blue: 0.45, alpha: 0.55)),
        dividerActiveColor: Color(#colorLiteral(red: 0.82, green: 0.55, blue: 0.15, alpha: 0.90)),
        panelBorderActive: Color(#colorLiteral(red: 0.70, green: 0.55, blue: 0.30, alpha: 0.55)),
        panelBorderInactive: Color(#colorLiteral(red: 0.60, green: 0.55, blue: 0.45, alpha: 0.38)),
        panelBorderWidth: 1.5,
        warmWhite: Color(#colorLiteral(red: 0.99, green: 0.97, blue: 0.92, alpha: 0.91)),
        zebraActiveEven: Color(#colorLiteral(red: 0.99, green: 0.975, blue: 0.94, alpha: 1)),
        zebraActiveOdd: Color(#colorLiteral(red: 0.98, green: 0.96, blue: 0.91, alpha: 1)),
        zebraInactiveEven: Color(#colorLiteral(red: 0.98, green: 0.975, blue: 0.965, alpha: 1)),
        zebraInactiveOdd: Color(#colorLiteral(red: 0.94, green: 0.935, blue: 0.92, alpha: 1)),
        filterActiveColor: Color(#colorLiteral(red: 0.75, green: 0.50, blue: 0.10, alpha: 0.8)),
        breadcrumbTextActive: Color(#colorLiteral(red: 0.35, green: 0.22, blue: 0.05, alpha: 1)),
        breadcrumbTextInactive: Color(#colorLiteral(red: 0.52, green: 0.44, blue: 0.30, alpha: 1)),
        breadcrumbBgActive: Color(#colorLiteral(red: 1.00, green: 0.97, blue: 0.91, alpha: 1)),
        breadcrumbBgInactive: Color(#colorLiteral(red: 0.99, green: 0.97, blue: 0.94, alpha: 1)),
        breadcrumbFontSize: 14,
        breadcrumbVariableColor: Color(#colorLiteral(red: 0.32, green: 0.02, blue: 0.08, alpha: 1)),
        panelBackgroundDark: Color(#colorLiteral(red: 0.156863, green: 0.137255, blue: 0.109804, alpha: 1)),
        panelTextDark: Color(#colorLiteral(red: 0.941176, green: 0.882353, blue: 0.784314, alpha: 1)),
        dirNameColorDark: Color(#colorLiteral(red: 1.000000, green: 0.784314, blue: 0.470588, alpha: 1)),
        selectionActiveDark: Color(#colorLiteral(red: 0.392157, green: 0.294118, blue: 0.117647, alpha: 1))
    )

    // MARK: - midnightTheme

    /// Midnight — dark blue like Nova / Sublime Text
    static let midnightTheme = ColorTheme(
        id: "midnight",
        name: "Midnight",
        panelBackground: Color(#colorLiteral(red: 0.117647, green: 0.137255, blue: 0.196078, alpha: 1)),
        panelText: Color(#colorLiteral(red: 0.823529, green: 0.843137, blue: 0.901961, alpha: 1)),
        dirNameColor: Color(#colorLiteral(red: 0.509804, green: 0.705882, blue: 1.000000, alpha: 1)),
        fileNameColor: Color(#colorLiteral(red: 0.823529, green: 0.843137, blue: 0.901961, alpha: 1)),
        symlinkColor: Color(#colorLiteral(red: 0.392157, green: 0.862745, blue: 0.784314, alpha: 1)),
        selectionActive: Color(#colorLiteral(red: 0.196078, green: 0.313725, blue: 0.509804, alpha: 1)),
        selectionInactive: Color(#colorLiteral(red: 0.156863, green: 0.196078, blue: 0.294118, alpha: 1)),
        selectionBorder: Color(#colorLiteral(red: 0.313725, green: 0.509804, blue: 0.862745, alpha: 0.6)),
        selectionLineWidth: 2.0,
        separatorColor: Color(#colorLiteral(red: 0.215686, green: 0.254902, blue: 0.352941, alpha: 1)),
        dialogBase: Color(#colorLiteral(red: 0.137255, green: 0.156863, blue: 0.227451, alpha: 1)),
        dialogStripe: Color(#colorLiteral(red: 0.109804, green: 0.129412, blue: 0.196078, alpha: 1)),
        accentColor: Color(#colorLiteral(red: 0.313725, green: 0.588235, blue: 1.000000, alpha: 1)),
        dialogBackground: Color(#colorLiteral(red: 0.117647, green: 0.137255, blue: 0.196078, alpha: 0.92)),
        hiddenFileColor: Color(#colorLiteral(red: 0.45, green: 0.48, blue: 0.55, alpha: 1)),
        markedFileColor: Color(#colorLiteral(red: 1.0, green: 0.45, blue: 0.35, alpha: 1)),
        parentEntryColor: Color(#colorLiteral(red: 0.55, green: 0.70, blue: 1.0, alpha: 1)),
        archivePathColor: Color(#colorLiteral(red: 0.50, green: 0.65, blue: 1.0, alpha: 1)),
        markedCountColor: Color(#colorLiteral(red: 1.0, green: 0.40, blue: 0.35, alpha: 1)),
        columnNameColor: Color(#colorLiteral(red: 0.50, green: 0.65, blue: 0.90, alpha: 1)),
        columnSizeColor: Color(#colorLiteral(red: 0.85, green: 0.50, blue: 0.60, alpha: 1)),
        columnKindColor: Color(#colorLiteral(red: 0.70, green: 0.60, blue: 0.50, alpha: 1)),
        columnDateColor: Color(#colorLiteral(red: 0.45, green: 0.75, blue: 0.55, alpha: 1)),
        columnPermissionsColor: Color(#colorLiteral(red: 0.65, green: 0.60, blue: 0.85, alpha: 1)),
        columnOwnerColor: Color(#colorLiteral(red: 0.50, green: 0.80, blue: 0.65, alpha: 1)),
        columnGroupColor: Color(#colorLiteral(red: 0.70, green: 0.55, blue: 0.80, alpha: 1)),
        columnChildCountColor: Color(#colorLiteral(red: 0.75, green: 0.70, blue: 0.50, alpha: 1)),
        columnDividerColor: Color(#colorLiteral(red: 0.28, green: 0.35, blue: 0.50, alpha: 1)),
        dividerNormalColor: Color(#colorLiteral(red: 0.35, green: 0.40, blue: 0.55, alpha: 0.60)),
        dividerActiveColor: Color(#colorLiteral(red: 0.40, green: 0.60, blue: 1.0, alpha: 0.90)),
        panelBorderActive: Color(#colorLiteral(red: 0.35, green: 0.50, blue: 0.80, alpha: 0.60)),
        panelBorderInactive: Color(#colorLiteral(red: 0.30, green: 0.35, blue: 0.50, alpha: 0.40)),
        panelBorderWidth: 1.5,
        warmWhite: Color(#colorLiteral(red: 0.16, green: 0.18, blue: 0.26, alpha: 0.50)),
        zebraActiveEven: Color(#colorLiteral(red: 0.14, green: 0.16, blue: 0.24, alpha: 1)),
        zebraActiveOdd: Color(#colorLiteral(red: 0.12, green: 0.14, blue: 0.21, alpha: 1)),
        zebraInactiveEven: Color(#colorLiteral(red: 0.15, green: 0.15, blue: 0.18, alpha: 1)),
        zebraInactiveOdd: Color(#colorLiteral(red: 0.12, green: 0.12, blue: 0.15, alpha: 1)),
        filterActiveColor: Color(#colorLiteral(red: 0.40, green: 0.65, blue: 1.0, alpha: 0.8)),
        breadcrumbTextActive: Color(#colorLiteral(red: 0.65, green: 0.78, blue: 1.00, alpha: 1)),
        breadcrumbTextInactive: Color(#colorLiteral(red: 0.42, green: 0.50, blue: 0.68, alpha: 1)),
        breadcrumbBgActive: Color(#colorLiteral(red: 0.14, green: 0.17, blue: 0.26, alpha: 1)),
        breadcrumbBgInactive: Color(#colorLiteral(red: 0.12, green: 0.14, blue: 0.22, alpha: 1)),
        breadcrumbFontSize: 14,
        breadcrumbVariableColor: Color(#colorLiteral(red: 0.95, green: 0.45, blue: 0.55, alpha: 1)),
        panelBackgroundDark: nil,
        panelTextDark: nil,
        dirNameColorDark: nil,
        selectionActiveDark: nil
    )

    // MARK: - solarizedTheme

    /// Solarized — classic terminal palette
    static let solarizedTheme = ColorTheme(
        id: "solarized",
        name: "Solarized",
        panelBackground: Color(#colorLiteral(red: 0.992157, green: 0.964706, blue: 0.890196, alpha: 1)),
        panelText: Color(#colorLiteral(red: 0.396078, green: 0.482353, blue: 0.513725, alpha: 1)),
        dirNameColor: Color(#colorLiteral(red: 0.149020, green: 0.545098, blue: 0.823529, alpha: 1)),
        fileNameColor: Color(#colorLiteral(red: 0.396078, green: 0.482353, blue: 0.513725, alpha: 1)),
        symlinkColor: Color(#colorLiteral(red: 0.164706, green: 0.631373, blue: 0.596078, alpha: 1)),
        selectionActive: Color(#colorLiteral(red: 0.933333, green: 0.909804, blue: 0.835294, alpha: 1)),
        selectionInactive: Color(#colorLiteral(red: 0.576471, green: 0.631373, blue: 0.631373, alpha: 0.2)),
        selectionBorder: Color(#colorLiteral(red: 0.149020, green: 0.545098, blue: 0.823529, alpha: 0.4)),
        selectionLineWidth: 2.0,
        separatorColor: Color(#colorLiteral(red: 0.576471, green: 0.631373, blue: 0.631373, alpha: 0.5)),
        dialogBase: Color(#colorLiteral(red: 0.980392, green: 0.956863, blue: 0.870588, alpha: 1)),
        dialogStripe: Color(#colorLiteral(red: 0.960784, green: 0.933333, blue: 0.839216, alpha: 1)),
        accentColor: Color(#colorLiteral(red: 0.149020, green: 0.545098, blue: 0.823529, alpha: 1)),
        dialogBackground: Color(#colorLiteral(red: 0.992157, green: 0.964706, blue: 0.890196, alpha: 0.92)),
        hiddenFileColor: Color(#colorLiteral(red: 0.58, green: 0.63, blue: 0.63, alpha: 1)),
        markedFileColor: Color(#colorLiteral(red: 0.86, green: 0.20, blue: 0.18, alpha: 1)),
        parentEntryColor: Color(#colorLiteral(red: 0.15, green: 0.55, blue: 0.82, alpha: 1)),
        archivePathColor: Color(#colorLiteral(red: 0.15, green: 0.55, blue: 0.82, alpha: 1)),
        markedCountColor: Color(#colorLiteral(red: 0.86, green: 0.20, blue: 0.18, alpha: 1)),
        columnNameColor: Color(#colorLiteral(red: 0.15, green: 0.55, blue: 0.82, alpha: 1)),
        columnSizeColor: Color(#colorLiteral(red: 0.52, green: 0.60, blue: 0.0, alpha: 1)),
        columnKindColor: Color(#colorLiteral(red: 0.71, green: 0.54, blue: 0.0, alpha: 1)),
        columnDateColor: Color(#colorLiteral(red: 0.16, green: 0.63, blue: 0.60, alpha: 1)),
        columnPermissionsColor: Color(#colorLiteral(red: 0.60, green: 0.20, blue: 0.00, alpha: 1)),
        columnOwnerColor: Color(#colorLiteral(red: 0.52, green: 0.60, blue: 0.00, alpha: 1)),
        columnGroupColor: Color(#colorLiteral(red: 0.71, green: 0.54, blue: 0.00, alpha: 1)),
        columnChildCountColor: Color(#colorLiteral(red: 0.42, green: 0.16, blue: 0.51, alpha: 1)),
        columnDividerColor: Color(#colorLiteral(red: 0.45, green: 0.53, blue: 0.54, alpha: 1)),
        dividerNormalColor: Color(#colorLiteral(red: 0.58, green: 0.63, blue: 0.63, alpha: 0.50)),
        dividerActiveColor: Color(#colorLiteral(red: 0.15, green: 0.55, blue: 0.82, alpha: 0.90)),
        panelBorderActive: Color(#colorLiteral(red: 0.15, green: 0.55, blue: 0.82, alpha: 0.50)),
        panelBorderInactive: Color(#colorLiteral(red: 0.58, green: 0.63, blue: 0.63, alpha: 0.35)),
        panelBorderWidth: 1.5,
        warmWhite: Color(#colorLiteral(red: 0.99, green: 0.96, blue: 0.89, alpha: 0.50)),
        zebraActiveEven: Color(#colorLiteral(red: 0.99, green: 0.965, blue: 0.89, alpha: 1)),
        zebraActiveOdd: Color(#colorLiteral(red: 0.96, green: 0.94, blue: 0.86, alpha: 1)),
        zebraInactiveEven: Color(#colorLiteral(red: 0.97, green: 0.96, blue: 0.94, alpha: 1)),
        zebraInactiveOdd: Color(#colorLiteral(red: 0.93, green: 0.92, blue: 0.90, alpha: 1)),
        filterActiveColor: Color(#colorLiteral(red: 0.15, green: 0.55, blue: 0.82, alpha: 0.8)),
        breadcrumbTextActive: Color(#colorLiteral(red: 0.15, green: 0.45, blue: 0.72, alpha: 1)),
        breadcrumbTextInactive: Color(#colorLiteral(red: 0.42, green: 0.52, blue: 0.55, alpha: 1)),
        breadcrumbBgActive: Color(#colorLiteral(red: 0.99, green: 0.97, blue: 0.91, alpha: 1)),
        breadcrumbBgInactive: Color(#colorLiteral(red: 0.97, green: 0.96, blue: 0.94, alpha: 1)),
        breadcrumbFontSize: 14,
        breadcrumbVariableColor: Color(#colorLiteral(red: 0.32, green: 0.02, blue: 0.08, alpha: 1)),
        panelBackgroundDark: Color(#colorLiteral(red: 0.000000, green: 0.168627, blue: 0.211765, alpha: 1)),
        panelTextDark: Color(#colorLiteral(red: 0.513725, green: 0.580392, blue: 0.588235, alpha: 1)),
        dirNameColorDark: Color(#colorLiteral(red: 0.149020, green: 0.545098, blue: 0.823529, alpha: 1)),
        selectionActiveDark: Color(#colorLiteral(red: 0.027451, green: 0.211765, blue: 0.258824, alpha: 1))
    )

    // MARK: - allPresets

    static let allPresets: [ColorTheme] = [.defaultTheme, .warmTheme, .midnightTheme, .solarizedTheme]
}
