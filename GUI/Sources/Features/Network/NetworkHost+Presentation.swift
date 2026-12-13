// NetworkHost+Presentation.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Presentation labels shared by Network Neighborhood views.

import Foundation
import NetworkKit

// MARK: - Network host presentation
extension NetworkHost {
    // MARK: - Share Browser Eligibility
    var canShowShares: Bool {
        isExpandable && (serviceType == .smb || serviceType == .afp)
    }

    // MARK: - Device Model Symbol
    var profileSymbol: String {
        let model = modelName?.lowercased() ?? ""
        if model.contains("macbook") { return "laptopcomputer" }
        if model.contains("mac mini") || model.contains("macmini") { return "macmini" }
        if model.contains("mac studio") { return "macstudio" }
        if model.contains("iphone") { return "iphone" }
        if model.contains("ipad") { return "ipad" }
        if model.contains("apple tv") { return "appletv" }
        return systemIconName
    }

    var nodeTypeLabel: String {
        switch nodeType {
        case .printer: return "Printer"
        case .mobileDevice: return "Mobile Device"
        case .fileServer: return "File Server"
        case .generic: return "Network Device"
        }
    }
}
