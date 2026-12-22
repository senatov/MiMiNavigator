// DualDirectoryScanner+GeoTags.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 10.05.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Background GPS metadata detection for image badge overlays.

import FileModelKit
import Foundation
import ScannerKit

// MARK: - Geo-tag publishing
extension DualDirectoryScanner {

    // MARK: - Geo-tag scan scheduling
    @MainActor
    func scheduleGeoTagScan(_ files: [CustomFile], for side: FavPanelSide, path: String) {
        let candidates = files.compactMap { file -> PanelGeoTagScans.Candidate? in
            guard !file.isDirectory, !ParentDirectoryEntry.isParentEntry(file),
                  !appState.geoTaggedPaths.contains(file.pathStr),
                  GeoTagScanner.isGeoCapable(file.fileExtension) else { return nil }
            return .init(path: file.pathStr, url: file.urlValue, modified: file.modifiedDate)
        }
        appState.geoTagScans.replace(candidates, side: side, directory: path) { [weak self] tagged in
            self?.applyGeoTaggedPaths(tagged, for: side, path: path)
        }
    }

    // MARK: - Geo-tag scan result publishing
    @MainActor
    func applyGeoTaggedPaths(_ taggedPaths: Set<String>, for side: FavPanelSide, path: String) {
        guard appState.path(for: side) == path else { return }
        let before = appState.geoTaggedPaths
        appState.geoTaggedPaths.formUnion(taggedPaths)
        GeoTagScanner.applyGeoTags(taggedPaths, to: displayedFilesBinding(for: side))
        guard appState.geoTaggedPaths != before else { return }
        log.debug("[GeoTag] applied \(taggedPaths.count) geotags side=\(side)")
        appState.bumpFilesVersion(for: side)
        log.debug("[GeoTag] bumped filesVersion side=\(side)")
    }
}
