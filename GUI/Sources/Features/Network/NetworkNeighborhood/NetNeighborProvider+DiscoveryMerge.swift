// NetNeighborProvider+DiscoveryMerge.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Merges router and SSDP discovery results into Network Neighborhood hosts.

import Foundation
import NetworkKit

// MARK: - Discovery result merging
extension NetworkNeighborhoodProvider {
    // MARK: - Merge SSDP devices
    func mergeSSDPDevices(_ devices: [SSDPDevice]) {
        for device in devices where !isLocalhostIP(device.address) {
            let fields = ["Address": device.address, "Manufacturer": device.manufacturer ?? "",
                          "Model": device.model ?? "", "Services": device.services.sorted().joined(separator: ", ")]
            addResolvedHost(name: device.name, hostName: device.address, port: device.port, serviceType: nil,
                            isPrinter: device.deviceClass == .printer, isGeneric: true, source: .ssdp, details: fields)
            guard let index = hosts.firstIndex(where: { $0.hostName == device.address }) else { continue }
            hosts[index].bonjourServices.formUnion(device.services)
            if hosts[index].deviceClass == .unknown { hosts[index].deviceClass = device.deviceClass }
            if let model = device.model { hosts[index].modelName = model }
            if let make = device.manufacturer { hosts[index].manufacturer = make }
        }
    }

    // MARK: - Merge DHCP Records Against the Current Sorted List
    func mergeFritzHosts(_ fritzHosts: [FritzBoxHost]) {
        for record in fritzHosts where !record.ip.isEmpty && !isLocalhostIP(record.ip) {
            let fields = ["IPv4": record.ip, "Hostname": record.name, "MAC": record.mac, "Interface": record.interfaceType,
                          "Router status": record.isActive ? "Online" : "Offline"]
            if let index = hosts.firstIndex(where: {
                NetworkHostIdentity.matches($0, name: record.name, hostName: record.ip)
            }) {
                observe(.fritz, host: hosts[index], fields: fields)
                updateExistingHost(at: index, with: record)
            } else {
                addResolvedHost(name: record.name, hostName: record.ip, port: 0, serviceType: nil,
                                isPrinter: false, fritzMAC: record.mac, isOffline: !record.isActive,
                                source: .fritz, details: fields)
            }
        }
    }

    // MARK: - Update Router Details
    private func updateExistingHost(at index: Int, with fritzHost: FritzBoxHost) {
        if hosts[index].hostName.contains("@") || hosts[index].hostName.isEmpty {
            hosts[index].hostName = fritzHost.ip
            log.debug("[FritzBox] updated IP \(hosts[index].name) → \(fritzHost.ip)")
        }
        if hosts[index].rawMAC == nil && !fritzHost.mac.isEmpty { hosts[index].rawMAC = fritzHost.mac }
        let sources = observations[hosts[index].id] ?? [:]
        hosts[index].isOffline = !fritzHost.isActive && sources[.bonjour] == nil && sources[.ssdp] == nil && sources[.fing] == nil
        let existingName = hosts[index].name
        if isMobilePlaceholderHostName(existingName), !fritzHost.name.isEmpty {
            hosts[index].name = fritzHost.name
            if hosts[index].deviceClass == .appleMobile,
                let refinedClass = NetworkDeviceFingerprinter.classifyByName(fritzHost.name, hostName: fritzHost.ip),
                refinedClass.isMobile
            {
                hosts[index].deviceClass = refinedClass
            }
            log.info("[FritzBox] renamed '\(existingName)' → '\(fritzHost.name)' (\(fritzHost.ip))")
        }
    }

    private func isMobilePlaceholderHostName(_ name: String) -> Bool {
        let value = name.lowercased()
        return value.hasPrefix("apple device") || value.hasPrefix("iphone / ipad")
            || value.hasPrefix("iphone (") || value.hasPrefix("ipad (")
    }
}
