//
//  File.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 12.04.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//


import AVFoundation
import AVKit
import AppKit
import SwiftyBeaver
import UniformTypeIdentifiers


@MainActor
extension MediaInfoPanel {
    // MARK: - Actions
    @objc func copyPathAction() {
        guard let url = currentURL else { return }
        copyToPasteboard(url.path)
    }

    @objc func copyAllAction() {
        copyToPasteboard(rawText)
    }

    func copyToPasteboard(_ string: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(string, forType: .string)
    }

    @objc func revealAction() {
        guard let url = currentURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    @objc func closeAction() { hide() }

    // MARK: - Return focus and advance in the file panel's current order
    func advanceSelection(after source: URL, deletingOriginal: Bool, on side: FavPanelSide, appState: AppState) {
        WindowContextResolver.presentationHost(excluding: panel, preferMain: true)?.makeKey()
        let files = appState.displayedFiles(for: side)
        let sourcePath = source.standardizedFileURL.path
        guard let index = files.firstIndex(where: { $0.urlValue.standardizedFileURL.path == sourcePath }) else { return }
        let successor = files.dropFirst(index + 1).first(where: { !$0.isDirectory && !$0.isSymbolicDirectory })
        let predecessor = deletingOriginal ? files.prefix(index).last(where: { !$0.isDirectory && !$0.isSymbolicDirectory }) : nil
        let selection = successor ?? predecessor ?? files[index]
        appState.select(selection, on: side)
        log.debug("[MediaConvert] Returned focus to \(side), selected \(selection.nameStr)")
    }
}
