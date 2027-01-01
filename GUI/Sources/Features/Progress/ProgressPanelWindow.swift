// ProgressPanelWindow.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 28.05.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: NSPanel subclass that reports direct user interaction and
//   starts header drag sessions so the panel stays movable without
//   isMovableByWindowBackground (which steals button and log text view clicks).

import AppKit

// MARK: - ProgressPanelWindow

final class ProgressPanelWindow: NSPanel {
    var onInteraction: (() -> Void)?
    var onPrimaryMouseDown: ((NSEvent) -> Void)?
    var onPrimaryMouseUp: ((NSEvent) -> Void)?
    /// Header drag handle rect in window base coordinates (nil = no handle).
    /// A left mouse down inside it starts a drag session via performDrag(with:).
    var headerDragRect: (() -> NSRect?)?

    // MARK: - Send Event
    override func sendEvent(_ event: NSEvent) {
        if Self.isUserInteraction(event) {
            onInteraction?()
        }
        if event.type == .leftMouseDown {
            onPrimaryMouseDown?(event)
            if let dragRect = headerDragRect?(), dragRect.contains(event.locationInWindow) {
                performDrag(with: event)
                return
            }
        }
        super.sendEvent(event)
        if event.type == .leftMouseUp {
            onPrimaryMouseUp?(event)
        }
    }

    // MARK: - Interaction Filter
    private static func isUserInteraction(_ event: NSEvent) -> Bool {
        switch event.type {
        case .keyDown,
             .leftMouseDown,
             .leftMouseDragged,
             .rightMouseDown,
             .rightMouseDragged,
             .otherMouseDown,
             .otherMouseDragged,
             .scrollWheel:
            return true
        default:
            return false
        }
    }
}
