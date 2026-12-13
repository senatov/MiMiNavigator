// NetworkDeviceInfoLoader.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Loads network device details without coupling probes to popup presentation.

import AppKit
import Foundation
import NetworkKit

// MARK: - Device Info Entry
struct DeviceInfoEntry: Identifiable, Sendable {
    let label: String
    let value: String
    var id: String { "\(label)|\(value)" }
}

// MARK: - Network Device Info Loader
struct NetworkDeviceInfoLoader {
    let host: NetworkHost

    // MARK: - On-Demand Details
    func load() async -> [DeviceInfoEntry] {
        var result: [DeviceInfoEntry] = []
        if host.canShowShares {
            let status = await NetworkAuthService.credentialStatus(for: host.hostName)
            result.append(.init(label: "Share credentials", value: status))
        }
        if let mac = host.macAddress, host.manufacturer == nil, !Task.isCancelled {
            result.append(.init(label: "MAC vendor", value: await MACVendorService.shared.lookup(mac)))
        }
        if !Task.isCancelled, !host.isOffline, host.deviceClass == .printer || host.nodeType == .printer {
            result.append(contentsOf: await probePrinterIPP())
        }
        return result
    }

    // MARK: - Printer Probe
    private func probePrinterIPP() async -> [DeviceInfoEntry] {
        let rawHost = !host.hostName.isEmpty && host.hostName != "(nil)" ? host.hostName : host.hostDisplayName
        let address = rawHost.contains("@") || (rawHost.contains(":") && !rawHost.contains("."))
            ? host.hostDisplayName : rawHost
        guard !address.isEmpty, let url = URL(string: "http://\(address):631/printers"),
              let (data, _) = try? await URLSession.shared.data(from: url) else { return [] }
        let output = String(data: data, encoding: .utf8) ?? ""
        return [("Model", "printer-make-and-model"), ("Info", "printer-info")].compactMap { label, tag in
            extractedPrinterValue(in: output, tag: tag).map { DeviceInfoEntry(label: label, value: $0) }
        }
    }

    private func extractedPrinterValue(in output: String, tag: String) -> String? {
        guard let start = output.range(of: tag + "</b>"),
              let end = output[start.upperBound...].range(of: "<") else { return nil }
        let value = String(output[start.upperBound..<end.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}
