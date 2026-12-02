// ToolbarItemID.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 24.02.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Enumeration of all customisable toolbar buttons.
//   Provides metadata (label, SF symbol, help text) used by both
//   the live toolbar and the Customize Toolbar dialog.

import Foundation

// MARK: - Toolbar Item Identifier
/// Every button slot that can appear in the top toolbar.
/// Raw value is the stable persistence key stored in UserDefaults.
enum ToolbarItemID: String, CaseIterable, Identifiable, Codable, Sendable {

    case refresh        = "refresh"
    case hiddenFiles    = "hiddenFiles"
    case swapPanels     = "swapPanels"
    case compare        = "compare"
    case network        = "network"
    case connectServer  = "connectServer"
    case findFiles      = "findFiles"
    case multiRename    = "multiRename"
    case settings       = "settings"
    case feedback       = "feedback"
    case preview        = "preview"
    case memory         = "memory"
    case threads        = "threads"
    case buildInfo      = "buildInfo"  // reserved for migration; badge stays centered
    case menuBarToggle  = "menuBarToggle"  // fixed — cannot be removed from toolbar

    var id: String { rawValue }

    // MARK: - Display metadata

    /// Fixed items that cannot be removed from the toolbar (always visible).
    var isFixed: Bool { self == .menuBarToggle || self == .buildInfo }
    var isPrimaryAction: Bool {
        switch self {
        case .refresh, .hiddenFiles, .findFiles, .preview: true
        default: false
        }
    }

    var isStatusBadge: Bool { self == .memory || self == .threads }

    /// Short label shown below icon in the dialog palette.
    var label: String {
        switch self {
        case .refresh:        return "Refresh"
        case .hiddenFiles:    return "Hidden Files"
        case .swapPanels:     return "Swap Panels"
        case .compare:        return "Compare"
        case .network:        return "Network"
        case .connectServer:  return "Connect"
        case .findFiles:      return "Find Files"
        case .multiRename:    return "Multi-Rename"
        case .settings:       return "Settings"
        case .feedback:       return "Feedback"
        case .preview:        return "Preview"
        case .memory:         return "Memory"
        case .threads:        return "Threads"
        case .buildInfo:      return "Build Info"
        case .menuBarToggle:  return "Menu Bar"
        }
    }

    /// SF Symbol name for the button icon.
    /// Icons follow established macOS / Finder / Total Commander conventions:
    ///   • gearshape — universally recognized "Settings" (Finder, System Prefs, every major app)
    ///   • link — "Connect" action (Safari, Transmit, Cyberduck, Forklift)
    ///   • menubar.rectangle — native macOS "menu bar" concept
    var systemImage: String {
        switch self {
        case .refresh:        return "arrow.triangle.2.circlepath"
        case .hiddenFiles:    return "eye.slash"
        case .swapPanels:     return "arrow.left.arrow.right"
        case .compare:        return "doc.text.magnifyingglass"
        case .network:        return "rectangle.connected.to.line.below"
        case .connectServer:  return "link"
        case .findFiles:      return "magnifyingglass"
        case .multiRename:    return "text.line.2.summary"
        case .settings:       return "gearshape"
        case .feedback:       return "bubble.left.and.text.bubble.right"
        case .preview:        return "rectangle.trailinghalf.inset.filled"
        case .memory:         return "memorychip"
        case .threads:        return "cpu"
        case .buildInfo:      return "info.circle"
        case .menuBarToggle:  return "menubar.rectangle"
        }
    }

    /// Tooltip / help text used in the palette.
    var helpText: String {
        switch self {
        case .refresh:        return "Refresh file lists (⌘R)"
        case .hiddenFiles:    return "Show / hide hidden files (⌘.)"
        case .swapPanels:     return "Swap left and right panel directories"
        case .compare:        return "Compare items via diff tool (⌘D)"
        case .network:        return "Network Neighborhood (⌘N)"
        case .connectServer:  return "Connect to Server (⌃N)"
        case .findFiles:      return "Find Files (⇧⌘F)"
        case .multiRename:    return "Rename multiple items"
        case .settings:       return "Settings (⌘,)"
        case .feedback:       return "Open MiMiNavigator feedback options"
        case .preview:        return "Show / hide Preview pane (⇧⌘P)"
        case .memory:         return "Show live application memory use"
        case .threads:        return "Show live application thread count"
        case .buildInfo:      return "Show build and release information"
        case .menuBarToggle:  return "Toggle menu bar visibility"
        }
    }

    // MARK: - Factory default order
    // menuBarToggle always at end and is not in this list — it's appended unconditionally
    static let defaultOrder: [ToolbarItemID] = [
        .refresh,
        .hiddenFiles,
        .swapPanels,
        .compare,
        .network,
        .connectServer,
        .findFiles,
        .preview,
        .multiRename,
        .settings,
        .feedback,
        .memory,
        .threads,
    ]

    static let defaultVisible = defaultOrder.filter { $0 != .multiRename }
}
