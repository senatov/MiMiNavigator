//
//  MediaInfoPanelWindowDelegate.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 20.04.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//

import AVKit
import AppKit
import SwiftUI

// MARK: - MediaInfoPanelWindowDelegate
final class MediaInfoPanelWindowDelegate: NSObject, NSWindowDelegate {
    @MainActor static let shared = MediaInfoPanelWindowDelegate()

    func windowWillClose(_ notification: Notification) {
        guard let closedWindow = notification.object as? NSWindow else { return }
        Task { @MainActor in
            let controller = MediaInfoPanel.shared
            guard controller.panel === closedWindow else { return }
            controller.stopVideoPlayback()
            closedWindow.contentView = nil
            controller.playerView = nil
            controller.previewImage = nil
            controller.previewMode = .none
            controller.isAnimatedImagePreview = false
            controller.currentVideoURL = nil
            controller.currentURL = nil
            controller.currentCoordinates = nil
            controller.mediaFiles.removeAll()
            controller.currentIndex = 0
            controller.availableFormats = []
            controller.availablePresets = []
            controller.rawText = ""
            controller.panel = nil
            controller.panelCreated = false
        }
    }
}
