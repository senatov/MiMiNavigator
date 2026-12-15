// DragOverlayView.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 16.03.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: NSViewRepresentable wrapper for DragNSView (AppKit drag source)

import AppKit
import FileModelKit
import SwiftUI


// MARK: - DragOverlayView
struct DragOverlayView: NSViewRepresentable {
    @Environment(AppState.self) var appState
    @Environment(DragDropManager.self) var dragDropManager
    let panelSide: FavPanelSide
    weak var scrollView: NSScrollView?
    let rows: () -> [CustomFile]
    var gridFrames: [CustomFile.ID: CGRect]? = nil
    var onMouseDownFile: ((CustomFile, ClickModifiers) -> Void)? = nil


    func makeNSView(context: Context) -> DragNSView {
        let view = DragNSView(appState: appState)
        dragDropManager.dragOverlays.add(view)
        view.panelSide = panelSide
        view.dragDropManager = dragDropManager
        view.fileScrollView = scrollView
        view.currentRows = rows
        view.gridFrames = gridFrames
        view.onMouseDownFile = onMouseDownFile
        return view
    }


    func updateNSView(_ nsView: DragNSView, context: Context) {
        nsView.panelSide = panelSide
        nsView.dragDropManager = dragDropManager
        nsView.fileScrollView = scrollView
        nsView.currentRows = rows
        nsView.gridFrames = gridFrames
        nsView.onMouseDownFile = onMouseDownFile
    }

    // MARK: - Release detached panel callbacks
    static func dismantleNSView(_ view: DragNSView, coordinator: ()) {
        view.fileScrollView = nil
        view.currentRows = { [] }
        view.gridFrames = nil
        view.onMouseDownFile = nil
    }
}
