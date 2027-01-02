//
//  FileRow+AppManagedMountSize.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 18.05.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//

import Foundation

// MARK: - App Managed Mount Size
extension FileRow {

    // MARK: - Metadata task
    func runAppManagedMountMetadataTask(for url: URL) async {
        let sizeResolved = file.cachedShallowSize != nil || file.cachedDirectorySize != nil
        if file.cachedChildCount != nil && sizeResolved {
            return
        }
        let targetURL = await DirectorySizeTarget.resolve(url, name: file.nameStr)
        guard let metadata = await AppManagedMountMetadataProbe.partialMetadata(for: targetURL) else {
            log.debug("[FileRow] app-managed network mount metadata skipped for '\(file.nameStr)' path='\(targetURL.path)'")
            file.setDirectorySizeExact(false)
            return
        }
        guard !Task.isCancelled else { return }
        if let childCount = metadata.childCount {
            file.cachedChildCount = childCount
        }
        if let partialSize = metadata.partialSize {
            file.cachedShallowSize = partialSize
            file.cachedDirectorySize = nil
        }
        file.setDirectorySizeExact(false)
    }
}
