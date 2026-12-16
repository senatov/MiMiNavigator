// FileContextMenu+Sections.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 28.05.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Section composition for FileContextMenu.

import SwiftUI

// MARK: - Sections

extension FileContextMenu {
    // MARK: - Menu Content
    @ViewBuilder
    var menuContent: some View {
        menuButton(.open)
        if file.isAppBundle || file.isArchiveFile {
            menuButton(.browseContents)
        }
        OpenWithSubmenu(file: file, apps: resolvedApps)
        menuButton(.openOnOtherPanel)
        menuButton(.viewLister)
        archiveSourceIndicator
        mediaSection
        Divider()
        moreFileOperationsMenu
        Menu(contextTitle: "Open Location", systemImage: "mappin.and.ellipse") {
            menuButton(.openInNewTab)
            menuButton(.revealInFinder)
            menuButton(.console)
        }
        PanelShareMenu(url: file.urlValue, linksOnly: compact, includeMediaProvider: CloudflareR2ShareService.isMedia(file.urlValue)) {
            performAction(.share)
        }
        if !compact { menuButton(.getInfo) }
    }

    // MARK: - Media
    @ViewBuilder
    var mediaSection: some View {
        if isMediaFile {
            Button {
                FileContextMenuLog.logMediaInfo(fileName: file.nameStr, path: filePath)
                MediaInfoGetter().getMediaInfoToFile(url: file.urlValue)
            } label: {
                ContextMenuLabel("Media Info & Convert", systemImage: "film")
            }
        }
    }
}
