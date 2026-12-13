// NetworkNeighborhoodView+ContextMenu.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Device copy and Web UI actions for Network Neighborhood.

import AppKit
import NetworkKit
import SwiftUI

// MARK: - Host Context Menu
extension NetworkNeighborhoodView {
    @ViewBuilder
    func hostContextMenu(_ host: NetworkHost) -> some View {
        Button { copyHostText(host.hostDisplayName) } label: {
            ContextMenuLabel("Copy Name: \"\(host.hostDisplayName)\"", systemImage: "doc.on.doc")
        }
        let ip = resolvedIP(host)
        if !ip.isEmpty {
            Button { copyHostText(ip) } label: {
                ContextMenuLabel("Copy IP: \(ip)", systemImage: "number")
            }
        }
        if let url = host.webUIURL {
            Button { copyHostText(url.absoluteString) } label: {
                ContextMenuLabel("Copy Web URL: \(url.absoluteString)", systemImage: "link")
            }
            Divider()
            Button { NSWorkspace.shared.open(url) } label: {
                ContextMenuLabel("Open Web UI", systemImage: "safari")
            }
        }
        if let mountURL = host.mountURL {
            Button { copyHostText(mountURL.absoluteString) } label: {
                ContextMenuLabel("Copy Mount URL", systemImage: "externaldrive")
            }
        }
        if let mac = host.macAddress {
            Divider()
            Button { copyHostText(mac) } label: {
                ContextMenuLabel("Copy MAC: \(mac)", systemImage: "antenna.radiowaves.left.and.right")
            }
        }
        Divider()
        Button { copyHostText(provider.profile(for: host).text) } label: {
            ContextMenuLabel("Copy All Info", systemImage: "doc.on.clipboard")
        }
    }

    private func copyHostText(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func resolvedIP(_ host: NetworkHost) -> String {
        let fields = NetworkDeviceProfile.address(host.hostName)
        return fields["IPv4"] ?? fields["IPv6"] ?? ""
    }
}
