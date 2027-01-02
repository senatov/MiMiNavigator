// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Panel metadata seed for top-level copy/move probes.

import FileModelKit
import Foundation

// MARK: - Known Item Info From Panel
extension KnownItemInfo {
    init(file: CustomFile) {
        var directorySize: Int64?
        var directorySizeIsExact = false
        if file.isDirectory {
            if file.sizeIsExact, let exact = file.cachedDirectorySize, exact >= 0 {
                directorySize = exact
                directorySizeIsExact = true
            } else if let cached = file.cachedDirectorySize, cached >= 0 {
                directorySize = cached
            } else if let shallow = file.cachedShallowSize, shallow >= 0 {
                directorySize = shallow
            }
        }
        self.init(
            size: file.sizeInBytes,
            isDirectory: file.isDirectory,
            directorySize: directorySize,
            directorySizeIsExact: directorySizeIsExact
        )
    }
}
