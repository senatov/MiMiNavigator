// NetNeighborProvider+Bonjour.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 19.02.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: NetServiceBrowserDelegate + NetServiceDelegate extensions.
//   Extracted from NetNeighborProvider.swift for single responsibility.

import Foundation
import NetworkKit

// MARK: - NetService sendability bridge
private final class NetServiceReference: @unchecked Sendable {
    let service: NetService

    init(_ service: NetService) {
        self.service = service
    }
}

// MARK: - NetServiceBrowserDelegate

extension NetworkNeighborhoodProvider: NetServiceBrowserDelegate {

    nonisolated func netServiceBrowser(
        _ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool
    ) {
        let name = service.name
        let senderType = service.type
        log.info("[Bonjour] found '\(name)' type=\(senderType)")
        let serviceReference = NetServiceReference(service)
        let browserID = ObjectIdentifier(browser)
        MainActor.assumeIsolated {
            guard isScanning, browsers.contains(where: { ObjectIdentifier($0) == browserID }) else { return }
            let pending = serviceReference.service
            pendingServices.append(pending)
            pending.delegate = self
            pending.resolve(withTimeout: 10)
        }
    }

    nonisolated private func macKey(from name: String) -> String? {
        let s = name.lowercased()
        guard s.count >= 17 else { return nil }
        let candidate = String(s.prefix(17))
        let parts = candidate.components(separatedBy: ":")
        guard parts.count == 6, parts.allSatisfy({ $0.count == 2 }) else { return nil }
        return candidate
    }

    nonisolated func netServiceBrowser(
        _ browser: NetServiceBrowser, didRemove service: NetService, moreComing: Bool
    ) {
        let name = service.name
        let type = service.type
        let browserID = ObjectIdentifier(browser)
        Task { @MainActor in
            guard isScanning, browsers.contains(where: { ObjectIdentifier($0) == browserID }) else { return }
            removeAdvertisement(name: name, type: type)
        }
    }

    nonisolated func netServiceBrowserDidStopSearch(_ browser: NetServiceBrowser) {
        log.debug("[Bonjour] browserDidStopSearch")
    }

    nonisolated func netServiceBrowser(
        _ browser: NetServiceBrowser, didNotSearch errorDict: [String: NSNumber]
    ) {
        log.warning("[Bonjour] didNotSearch error=\(errorDict)")
    }
}

// MARK: - NetServiceDelegate

extension NetworkNeighborhoodProvider: NetServiceDelegate {

    nonisolated func netServiceDidResolveAddress(_ sender: NetService) {
        let name = sender.name
        let hostName = sender.hostName ?? "(nil)"
        let resolvedHostName = address(from: sender.addresses, family: AF_INET) ?? hostName
        let ipv6 = address(from: sender.addresses, family: AF_INET6) ?? ""
        let port = sender.port
        let senderType = sender.type
        let senderID = ObjectIdentifier(sender)
        log.info("[Bonjour] resolved '\(name)' → \(resolvedHostName):\(port)")
        let isMobile = senderType == NetworkServiceCatalog.mobileType
        let isPrinter = !isMobile && NetworkServiceCatalog.isPrinter(senderType)
        let isGeneric = NetworkServiceCatalog.isGeneric(senderType)
        let serviceType =
            (isMobile || isPrinter || isGeneric)
            ? nil
            : NetworkServiceType.allCases.first { senderType.contains($0.rawValue) }
        Task { @MainActor in
            guard isScanning, pendingServices.contains(where: { ObjectIdentifier($0) == senderID }) else { return }
            let displayName =
                isMobile
                ? self.refinedMobileName(hostName: resolvedHostName, rawName: name)
                : name
            self.addResolvedHost(
                name: displayName, hostName: resolvedHostName,
                port: port, serviceType: serviceType,
                isPrinter: isPrinter,
                bonjourType: senderType,
                isMobile: isMobile,
                isGeneric: isGeneric, details: ["Hostname": hostName, "IPv6": ipv6]
            )
            self.pendingServices.removeAll { ObjectIdentifier($0) == senderID }
        }
    }

    nonisolated private func refinedMobileName(hostName: String, rawName: String) -> String {
        let hn =
            hostName
            .replacingOccurrences(of: ".local.", with: "")
            .replacingOccurrences(of: ".local", with: "")
            .lowercased()
        guard !hn.isEmpty && hn != "(nil)" else {
            if let at = rawName.firstIndex(of: "@") {
                return "iPhone / iPad (" + String(rawName[rawName.startIndex..<at].suffix(8)) + ")"
            }
            return "iPhone / iPad"
        }
        let isIP =
            hn.components(separatedBy: "-").count == 4
            && hn.components(separatedBy: "-").allSatisfy { Int($0) != nil }
        let label =
            isIP
            ? (macKey(from: rawName).map { String($0.suffix(8)) } ?? hn)
            : hn
        if hn.contains("ipad") { return "iPad (\(label))" }
        if hn.contains("iphone") || hn.contains("phone") { return "iPhone (\(label))" }
        if hn.contains("mabila") || hn.hasSuffix("-s-iphone") { return "iPhone (\(label))" }
        return "iPhone / iPad (\(label))"
    }

    // MARK: - Numeric address from resolved Bonjour service
    nonisolated private func address(from addresses: [Data]?, family: Int32) -> String? {
        guard let addresses else { return nil }
        for addressData in addresses {
            let result = addressData.withUnsafeBytes { rawBuffer -> String? in
                guard rawBuffer.count >= MemoryLayout<sockaddr>.size, let baseAddress = rawBuffer.baseAddress else { return nil }
                let socketAddress = baseAddress.assumingMemoryBound(to: sockaddr.self)
                guard socketAddress.pointee.sa_family == sa_family_t(family) else { return nil }
                var hostBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let status = getnameinfo(socketAddress, socklen_t(addressData.count), &hostBuffer, socklen_t(hostBuffer.count), nil, 0, NI_NUMERICHOST)
                guard status == 0 else { return nil }
                let endIndex = hostBuffer.firstIndex(of: 0) ?? hostBuffer.endIndex
                let bytes = hostBuffer[..<endIndex].map { UInt8(bitPattern: $0) }
                return String(decoding: bytes, as: UTF8.self)
            }
            if let result { return result }
        }
        return nil
    }

    nonisolated func netService(_ sender: NetService, didNotResolve errorDict: [String: NSNumber]) {
        log.warning("[Bonjour] didNotResolve '\(sender.name)' \(errorDict)")
    }
}
