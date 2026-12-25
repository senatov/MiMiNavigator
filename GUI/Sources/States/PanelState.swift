// PanelState.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 15.03.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Encapsulates ALL state belonging to a single file panel.
//              Eliminates left/right property duplication in AppState.

import FileModelKit
import Foundation

// MARK: - PanelState
struct PanelState {

    /// Current directory URL
    var currentDirectory: URL

    /// Optional user-facing breadcrumb path, e.g. "$HOME/Library".
    /// Scanner and file operations continue to use currentDirectory.
    var breadcrumbDisplayPath: String?

    /// Currently selected file
    var selectedFile: CustomFile? {
        didSet {
            if selectedFile?.isParentEntry != true {
                parentHighlighted = false
                parentKeyTime = nil
            }
        }
    }
    var parentKeyTime: ContinuousClock.Instant?

    // MARK: - Filter
    var filterQuery: String = ""
    var parentHighlighted = false
    var listingFailure: PanelListingFailure?

    // MARK: - Marks (Total Commander style)
    var markedFiles: Set<String> = []

    // MARK: - Index tracking
    var selectedIndex: Int = 0
    var visibleIndex: Int = 0

    // MARK: - Archive
    var archiveState = ArchiveNavigationState()
    var archiveAncestors: [ArchiveNavigationState] = []

    // MARK: - Search Results
    var searchResultsPath: String?

    // MARK: - Version counter for change detection
    var filesVersion: Int = 0
    var metadataVersion: Int = 0

    // MARK: - Disk Space
    var diskSpaceStatus: VolumeStatusInfo.Capacity?

    // MARK: - Saved local URL (before remote connection)
    var savedLocalURL: URL?

    // MARK: - Navigation history (legacy bridge)
    var navigationHistory: PanelNavigationHistory?
}
