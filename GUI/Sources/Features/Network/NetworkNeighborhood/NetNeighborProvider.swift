// NetworkNeighborhoodProvider.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 19.02.2026.
//             BRW/iRobot classify; mobile rename via FritzBox; SASCHA=Windows via fingerprint
// Copyright © 2026 Senatov. All rights reserved.
// Description: Bonjour-based network host discovery + lazy share enumeration + FritzBox TR-064

import Darwin
import NetworkKit
import Foundation
import Network

// MARK: - Discovers LAN hosts via Bonjour + FritzBox, enumerates shares via NetFS
@MainActor
final class NetworkNeighborhoodProvider: NSObject, ObservableObject {

    static let shared = NetworkNeighborhoodProvider()

    @Published var hosts: [NetworkHost] = []
    @Published private(set) var isScanning: Bool = false

    @Published var observations: [UUID: [NetworkDeviceProfile.Source: NetworkDeviceProfile.Observation]] = [:]
    @Published private var previous: [NetworkHost] = []
    private var work: [Task<Void, Never>] = []
    private var lastDiscovery: Date?
    private(set) var cachedIDs = Set<UUID>()
    @Published var visits: [NetworkVisit] = []
    var displayHosts: [NetworkHost] {
        let fresh = Set(hosts.map { $0.hostName.lowercased() })
        return hosts + previous.filter { !fresh.contains($0.hostName.lowercased()) }
    }

    var browsers: [NetServiceBrowser] = []
    // Keep NetService objects alive until resolved (otherwise delegate never fires)
    var pendingServices: [NetService] = []
    private var scanGeneration: Int = 0

    override private init() { super.init() }

    // MARK: - Start discovery
    func startDiscovery() {
        guard !isScanning else { return }
        log.info("[Network] startDiscovery — Bonjour + FritzBox")
        let lifetime = UserDefaults.standard.object(forKey: "network.cacheMinutes") as? Int ?? 5
        let valid = lastDiscovery.map { Date().timeIntervalSince($0) < Double(lifetime * 60) } ?? false
        previous = valid ? hosts : []
        visits = NetworkVisit.saved
        cachedIDs = Set(previous.map(\.id))
        let ids = cachedIDs
        observations = observations.filter { ids.contains($0.key) }
        hosts.removeAll()
        browsers.removeAll()
        pendingServices.removeAll()
        isScanning = true
        scanGeneration += 1
        let generation = scanGeneration
        mergeConfiguredLocalServers()

        for svcType in NetworkServiceCatalog.browseTypes {
            let browser = NetServiceBrowser()
            browser.schedule(in: .main, forMode: .common)
            browser.delegate = self
            browser.searchForServices(ofType: svcType, inDomain: "local.")
            browsers.append(browser)
        }

        work.append(Task {
            let records = await FritzBoxDiscovery.allHosts()
            guard !Task.isCancelled, generation == scanGeneration else { return }
            mergeFritzHosts(records)
        })
        work.append(Task {
            let devices = await SSDPDiscovery.discover()
            guard !Task.isCancelled, generation == scanGeneration else { return }
            mergeSSDPDevices(devices)
        })
        if FingLocalAPISettings.isEnabled {
            work.append(Task {
                do {
                    let devices = try await FingLocalAPIClient.shared.fetchDevices()
                    guard !Task.isCancelled, generation == scanGeneration else { return }
                    mergeFingDevices(devices)
                } catch {
                    if !Task.isCancelled { log.debug("[Fing] unavailable: \(error.localizedDescription)") }
                }
            })
        }
        work.append(Task {
            do { try await Task.sleep(for: .seconds(14)) } catch { return }
            guard generation == scanGeneration else { return }
            stopDiscovery()
        })
    }

    // MARK: - Detect if IP belongs to this Mac
    func isLocalhostIP(_ ip: String) -> Bool {
        if ip == "127.0.0.1" || ip == "::1" { return true }
        var ifaddr: UnsafeMutablePointer<ifaddrs>? = nil
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return false }
        defer { freeifaddrs(ifaddr) }
        var cur: UnsafeMutablePointer<ifaddrs>? = first
        while let c = cur {
            defer { cur = c.pointee.ifa_next }
            guard let sa = c.pointee.ifa_addr,
                sa.pointee.sa_family == UInt8(AF_INET)
            else { continue }
            // Safe sockaddr → sockaddr_in cast via withMemoryRebound
            let matches = sa.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { sin in
                var sinCopy = sin.pointee
                var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                inet_ntop(AF_INET, &sinCopy.sin_addr, &buf, socklen_t(INET_ADDRSTRLEN))
                return String(decoding: buf.prefix(while: { $0 != 0 }).map(UInt8.init), as: UTF8.self) == ip
            }
            if matches { return true }
        }
        return false
    }

    // MARK: - Stop all browsers + release pending services
    func stopDiscovery() {
        guard isScanning else { return }
        scanGeneration += 1
        work.forEach { $0.cancel() }
        work.removeAll()
        browsers.forEach { $0.delegate = nil; $0.stop() }
        browsers.removeAll()
        pendingServices.forEach { $0.delegate = nil; $0.stop() }
        pendingServices.removeAll()
        let stale = cachedIDs
        observations = observations.filter { !stale.contains($0.key) }
        previous.removeAll()
        cachedIDs.removeAll()
        lastDiscovery = Date()
        isScanning = false
        log.info("[Network] stopped discovery with \(hosts.count) hosts")
    }

    // MARK: - Load Shares on Demand
    func fetchShares(for hostID: NetworkHost.ID) async {
        guard let idx = hosts.firstIndex(where: { $0.id == hostID }) else { return }
        guard hosts[idx].canShowShares, !hosts[idx].sharesLoaded, !hosts[idx].sharesLoading else { return }
        hosts[idx].sharesLoading = true
        hosts[idx].shareLoadState = .idle
        log.info("[Network] fetchShares for '\(hosts[idx].name)'")
        let host = hosts[idx]
        let result = await NetworkShareEnumerator.enumerateShares(for: host)
        if let i = hosts.firstIndex(where: { $0.id == hostID }) {
            hosts[i].sharesLoading = false
            guard !Task.isCancelled else { return }
            observe(.shares, host: host, fields: ["Shares": result.shares.map(\.name).joined(separator: ", "), "Count": String(result.shares.count)])
            hosts[i].shares = result.shares
            hosts[i].sharesLoaded = true
            hosts[i].shareLoadState = result.loadState
        }
        log.info("[Network] '\(host.name)' shares: \(result.shares.map(\.name)) state=\(result.loadState.rawValue)")
    }

    func retryFetchShares(for hostID: NetworkHost.ID) async {
        guard let idx = hosts.firstIndex(where: { $0.id == hostID }) else { return }
        hosts[idx].sharesLoaded = false
        hosts[idx].sharesLoading = false
        hosts[idx].shares = []
        hosts[idx].shareLoadState = .idle
        await fetchShares(for: hostID)
    }

    // MARK: - Normalize name for dedup
    func normalizedName(_ raw: String) -> String {
        NetworkHostIdentity.normalized(raw)
    }

    // MARK: - Add or update host (dedup by normalized name)
    func addResolvedHost(
        name: String, hostName: String, port: Int,
        serviceType: NetworkServiceType?,
        isPrinter: Bool,
        bonjourType: String? = nil,
        isMobile: Bool = false,
        isGeneric: Bool = false,
        fritzMAC: String? = nil,
        isOffline: Bool = false,
        source: NetworkDeviceProfile.Source = .bonjour,
        details: [String: String] = [:]
    ) {
        guard !isLocalhostByName(name: name, hostName: hostName) else {
            log.debug("[Network] skip localhost: \(name)")
            return
        }

        var fields = NetworkDeviceProfile.address(hostName).merging(details) { _, value in value }
        if fields.isEmpty { fields["Hostname"] = hostName }
        if source == .bonjour { fields["Name"] = name }
        if let type = bonjourType, source == .bonjour {
            fields[serviceType?.displayName ?? type] = port > 0 ? "Advertised · \(port)" : "Advertised"
        }
        if let idx = hosts.firstIndex(where: {
            NetworkHostIdentity.matches($0, name: name, hostName: hostName)
        }) {
            observe(source, host: hosts[idx], fields: fields)
            if !isOffline { hosts[idx].isOffline = false }
            if let bt = bonjourType { hosts[idx].bonjourServices.insert(bt) }
            // Update hostName only if new one is usable for connections or Web UI.
            let newHNBetter =
                !hostName.isEmpty && hostName != "(nil)"
                && (hostName.contains(".") || hostName.first?.isNumber == true)
                && !hostName.contains("@")
                && hostName.rangeOfCharacter(from: .whitespacesAndNewlines) == nil
            if newHNBetter, observations[hosts[idx].id]?[.saved] == nil {
                hosts[idx].hostName = hostName
                if port > 0, serviceType == hosts[idx].serviceType { hosts[idx].port = port }
            }
            reclassifyIfNeeded(idx: idx)
            // Rename mobile placeholder if resolved name is better
            if isMobile {
                let existing = hosts[idx].name.lowercased()
                let isPlaceholder = existing.hasPrefix("apple device") || existing.hasPrefix("iphone / ipad")
                let newNameIsPlaceholder = name.hasPrefix("Apple Device") || name.hasPrefix("iPhone / iPad")
                if isPlaceholder && !newNameIsPlaceholder {
                    hosts[idx].name = name
                    log.info("[Network] mobile renamed '\(hosts[idx].name)' → '\(name)'")
                }
            }
            return
        }

        let nodeType: NetworkNodeType =
            isMobile
            ? .mobileDevice
            : isPrinter
                ? .printer
                : isGeneric ? .generic : .fileServer
        var host = NetworkHost(
            name: name, hostName: hostName, port: port,
            serviceType: serviceType ?? .smb, nodeType: nodeType)
        if let bt = bonjourType { host.bonjourServices.insert(bt) }
        // Store MAC: from FritzBox or extracted from mobile Bonjour name
        if host.rawMAC == nil {
            if let fm = fritzMAC, !fm.isEmpty {
                host.rawMAC = fm
            } else if isMobile {
                if let at = name.firstIndex(of: "@") {
                    host.rawMAC = String(name[name.startIndex..<at]).uppercased()
                } else if let at = hostName.firstIndex(of: "@") {
                    host.rawMAC = String(hostName[hostName.startIndex..<at]).uppercased()
                }
            }
        }
        host.isOffline = isOffline

        // Classify by name
        if host.deviceClass == .unknown {
            if let cls = NetworkDeviceFingerprinter.classifyByName(name, hostName: hostName) {
                host.deviceClass = cls
                if cls.isRouter { host.nodeType = .generic }
                if cls.isMobile { host.nodeType = .mobileDevice }
                if cls == .printer { host.nodeType = .printer }
            }
        }
        // Classify by Bonjour services when the name did not identify the device.
        if host.deviceClass == .unknown,
            let cls = NetworkDeviceFingerprinter.classifyByServices(host.bonjourServices)
        {
            host.deviceClass = cls
            if cls.isRouter { host.nodeType = .generic }
        }
        // Fallback classification from name patterns
        if host.deviceClass == .unknown {
            let nl = name.lowercased()
            if isMobile {
                host.deviceClass = .appleMobile
            } else if nl.hasPrefix("brw") {
                host.deviceClass = .printer
                host.nodeType = .printer
            } else if nl.hasPrefix("irobot") {
                host.deviceClass = .nas
                host.nodeType = .generic
            } else if nl.contains("fritz.repeater") {
                host.deviceClass = .router
                host.nodeType = .generic
            } else if nl == "ipad" {
                host.deviceClass = .iPad
                host.nodeType = .mobileDevice
            } else if nl == "iphone" || nl.hasPrefix("iphone") || nl.contains("-iphone") {
                host.deviceClass = .iPhone
                host.nodeType = .mobileDevice
            }
        }

        observe(source, host: host, fields: fields)
        for server in RemoteServerStore.shared.servers where server.host.lowercased() == hostName.lowercased() {
            observe(.saved, host: host, fields: ["Host": server.host, server.remoteProtocol.rawValue: "Configured · \(server.port)"])
        }
        hosts.append(host)
        hosts.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        log.info("[Network] added '\(name)' hn=\(hostName) class=\(host.deviceClass.label)")
    }

    func reclassifyIfNeeded(idx: Int) {
        guard hosts[idx].deviceClass == .unknown else { return }
        if let cls = NetworkDeviceFingerprinter.classifyByServices(hosts[idx].bonjourServices) {
            hosts[idx].deviceClass = cls
            if cls.isRouter { hosts[idx].nodeType = .generic }
        }
    }

    func isLocalhostByName(name: String, hostName: String) -> Bool {
        let macName = Host.current().localizedName ?? ""
        let n = name.lowercased()
        let hn = hostName.lowercased()
        let mac = macName.lowercased()
        return n == mac || n == mac.replacing(" ", with: "-") || hn == "127.0.0.1" || hn == "::1"
    }

    // MARK: - Remove Only Bonjour-Exclusive Entries
    func removeAdvertisement(name: String, type: String) {
        let ids = hosts.filter { $0.name == name && $0.bonjourServices.contains(type) }.map(\.id)
        for id in ids {
            guard let index = hosts.firstIndex(where: { $0.id == id }),
                  let entry = observations[id]?[.bonjour] else { continue }
            let key = NetworkServiceType(rawValue: type)?.displayName ?? type
            if observations[id]?[.saved]?.fields[key] == nil { hosts[index].bonjourServices.remove(type) }
            var fields = entry.fields
            fields[key] = nil
            if fields.values.contains(where: { $0.hasPrefix("Advertised") }) {
                observations[id]?[.bonjour] = .init(source: .bonjour, date: entry.date, fields: fields)
            } else {
                observations[id]?[.bonjour] = nil
                if observations[id]?.isEmpty == true { hosts.remove(at: index) }
            }
        }
    }
}
