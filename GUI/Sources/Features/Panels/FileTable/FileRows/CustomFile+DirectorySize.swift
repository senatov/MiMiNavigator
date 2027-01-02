// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Directory-size exactness changes that invalidate SwiftUI row identity.

import FileModelKit

// MARK: - Custom File Directory Size
extension CustomFile {
    // MARK: - Set Exactness
    func setDirectorySizeExact(_ exact: Bool) {
        guard sizeIsExact != exact else { return }
        sizeIsExact = exact
        sizeVersion &+= 1
    }
}
