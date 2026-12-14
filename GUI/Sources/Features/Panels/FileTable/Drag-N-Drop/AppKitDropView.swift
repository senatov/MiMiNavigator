// AppKitDropView.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 10.03.2026.
// Copyright © 2026 Senatov. All rights reserved.
import AppKit
import SwiftUI

// MARK: - AppKitDropView
struct AppKitDropView: NSViewRepresentable {
    let appState: AppState
    let dragDropManager: DragDropManager

    func makeNSView(context: Context) -> DropNSView {
        let view = DropNSView()
        view.appState = appState
        view.dragDropManager = dragDropManager
        return view
    }

    func updateNSView(_ nsView: DropNSView, context: Context) {
        nsView.appState = appState
        nsView.dragDropManager = dragDropManager
    }
}
