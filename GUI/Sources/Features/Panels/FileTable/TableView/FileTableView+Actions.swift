// FileTableView+Actions.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 04.02.2026.
// Copyright © 2024-2026 Senatov. All rights reserved.
// Description: Action handlers for FileTableView

import SwiftUI
import FileModelKit

// MARK: - Actions
extension FileTableView {
    func handlePanelBackgroundAction(_ action: PanelBackgroundAction) {
        log.debug("\(#function) action=\(action.rawValue) panel=\(panelSide)")
        CntMenuCoord.shared.handlePanelBackgroundAction(action, for: panelSide, appState: appState)
    }
}
