// FileAction.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 08.10.2025.
// Copyright © 2025-2026 Senatov. All rights reserved.
// Description: Context actions for files - aligned with Finder standards

import Foundation

// MARK: - FileAction
/// Represents context actions available for a regular file.
/// Actions are ordered to match Finder's context menu layout.
enum FileAction: String, CaseIterable, Identifiable {
    // Open section
    case open
    case openWith
    case openInNewTab
    case openOnOtherPanel
    case browseContents   // .app or archive-like file: browse contents explicitly
    
    // Quick Look
    case viewLister
    
    // Edit section
    case cut
    case copy
    case copyAsPathname
    case paste
    case duplicate
    case rename
    // Operations section
    case compress
    case pack
    case createLink
    case share
    case convertMedia
    // Navigation
    case revealInFinder
    case console
    // Danger zone
    case delete
    // Info section
    case attributes
    case getInfo
    // Create
    case newFolder
    case newFile
    // Cross-panel
    case mirrorPanel
    // Cloud
    case cloudLinkReadOnly

    var id: String { rawValue }

    /// Human-readable title for each action.
    var title: String {
        switch self {
        case .open: return "Open"
        case .openWith: return "Open With"
        case .openInNewTab: return "Open in New Tab"
        case .openOnOtherPanel: return DirectoryAction.openOnOtherPanel.title
        case .browseContents: return "Browse Contents"
        case .viewLister: return "Quick Look"
        case .cut: return "Cut"
        case .copy: return "Copy"
        case .copyAsPathname: return "Copy as Pathname"
        case .paste: return "Paste"
        case .duplicate: return "Duplicate"
        case .rename: return "Rename"
        case .compress: return "Compress"
        case .pack: return "Pack..."
        case .createLink: return "Make Alias"
        case .share: return "Share..."
        case .convertMedia: return "Convert Media..."
        case .revealInFinder: return "Show in Finder"
        case .console: return "Open in Terminal"
        case .delete: return "Move to Trash"
        case .attributes: return "Attributes…"
        case .getInfo: return "Get Info"
        case .newFolder: return "New Folder"
        case .newFile: return "New File"
        case .mirrorPanel: return "Mirror Panel"
        case .cloudLinkReadOnly: return "Share+Link (View)"
        }
    }

    /// SF Symbol for each action.
    var systemImage: String {
        switch self {
        case .open: return "arrow.up.doc"
        case .openWith: return "arrow.up.right.square"
        case .openInNewTab: return "plus.square"
        case .openOnOtherPanel: return DirectoryAction.openOnOtherPanel.systemImage
        case .browseContents: return "folder.badge.gearshape"
        case .viewLister: return "eye"
        case .cut: return "scissors"
        case .copy: return "doc.on.doc"
        case .copyAsPathname: return "link"
        case .paste: return "doc.on.clipboard"
        case .duplicate: return "plus.square.on.square"
        case .rename: return "pencil"
        case .compress: return "archivebox"
        case .pack: return "doc.zipper"
        case .createLink: return "link"
        case .share: return "square.and.arrow.up"
        case .convertMedia: return "arrow.triangle.2.circlepath"
        case .revealInFinder: return "folder"
        case .console: return "apple.terminal.fill"
        case .delete: return "trash"
        case .attributes: return "slider.horizontal.3"
        case .getInfo: return "info.circle"
        case .newFolder: return "folder.badge.plus"
        case .newFile: return "doc.badge.plus"
        case .mirrorPanel: return "arrow.left.arrow.right.square"
        case .cloudLinkReadOnly: return "link.badge.plus"
        }
    }
    
    /// Keyboard shortcut hint
    var shortcutHint: String? {
        switch self {
        case .cut: return "⌘X"
        case .copy: return "⌘C"
        case .copyAsPathname: return "⌥⌘C"
        case .paste: return "⌘V"
        case .openInNewTab: return "⌘T"
        case .duplicate: return "⌘D"
        case .rename: return "F2"
        case .delete: return "⌘⌫"
        case .getInfo: return "⌘I"
        case .newFolder: return "⇧⌘N"
        case .viewLister: return "Space"
        case .mirrorPanel: return "⌘="
        default: return nil
        }
    }
    
    /// Whether this action requires confirmation dialog
    var requiresConfirmation: Bool {
        switch self {
        case .delete: return true
        default: return false
        }
    }
    
    /// Whether this action opens a dialog for input
    var opensDialog: Bool {
        switch self {
        case .attributes, .pack, .createLink: return true
        default: return false
        }
    }
    
    /// Whether this action opens a submenu
    var hasSubmenu: Bool {
        switch self {
        case .openWith: return true
        default: return false
        }
    }
    
    /// Actions that should appear in the main context menu (Finder-style order)
    static var contextMenuActions: [FileAction] {
        [
            .open,
            .browseContents,
            .openWith,
            .openInNewTab,
            .viewLister,
            // divider
            .copyAsPathname,
            // divider
            .compress,
            .share,
            // divider
            .revealInFinder,
            .console,
            // divider — File Operations submenu: cut, copy, paste, duplicate, createLink, rename, delete, getInfo
            // divider
            .getInfo,
            // divider
        ]
    }
}
