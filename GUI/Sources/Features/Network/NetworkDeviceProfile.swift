import Foundation
import Network
import NetworkKit

// MARK: - Network Device Profile
struct NetworkDeviceProfile: Codable, Sendable {
    // MARK: - Source
    enum Source: String, Codable, Sendable {
        case saved = "Saved server", bonjour = "Bonjour", fritz = "FRITZ!Box", ssdp = "SSDP", fing = "Fing"
        case monitoring = "LibreNMS"
        case shares = "Share lookup", history = "Connection history", inventory = "Imported inventory"
    }

    // MARK: - Observation
    struct Observation: Codable, Identifiable, Sendable {
        let source: Source
        let date: Date
        let fields: [String: String]
        var id: String { source.rawValue }
    }

    let name: String
    let status: String
    let observations: [Observation]

    // MARK: - Display and Export
    var text: String {
        var lines = [name, status]
        for observation in observations {
            lines.append("\(observation.source.rawValue) · \(observation.date.formatted())")
            for key in observation.fields.keys.sorted() {
                lines.append("\(key): \(observation.fields[key] ?? "")")
            }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Export JSON
    func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    // MARK: - Availability
    static func status(_ host: NetworkHost, sources: Set<Source>, cached: Bool) -> String {
        if cached { return "Cached" }
        if host.shareLoadState == .authRequired { return "Authentication Required" }
        if host.isOffline && !sources.contains(.shares) { return "Offline" }
        if host.shareLoadState == .unavailable { return "Service unavailable" }
        if !sources.isDisjoint(with: [.bonjour, .ssdp, .fritz, .fing, .shares]) { return "Online" }
        return "Unknown"
    }

    // MARK: - Numeric Address
    static func address(_ value: String) -> [String: String] {
        if IPv4Address(value) != nil { return ["IPv4": value] }
        if IPv6Address(value) != nil { return ["IPv6": value] }
        return [:]
    }
}

// MARK: - Last Successful Connection
struct NetworkVisit: Codable {
    let host: String
    let scheme: String
    let path: String
    let date: Date
    static let key = "network.lastVisits"

    // MARK: - Extract Only Noncredential Fields
    init?(_ url: URL) {
        guard !url.isFileURL, let host = url.host, !host.isEmpty, let scheme = url.scheme else { return nil }
        self.host = host.lowercased()
        self.scheme = scheme.uppercased()
        path = url.path.isEmpty ? "/" : url.path
        date = Date()
    }

    // MARK: - Read History
    static var saved: [Self] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Self].self, from: data)) ?? []
    }

    // MARK: - Update History
    static func record(_ url: URL) {
        guard let visit = Self(url) else { return }
        let visits = [visit] + saved.filter { $0.host != visit.host }.prefix(99)
        UserDefaults.standard.set(try? JSONEncoder().encode(visits), forKey: key)
    }
}

// MARK: - Device Observations
extension NetworkNeighborhoodProvider {
    // MARK: - Record a Single Source
    func observe(_ source: NetworkDeviceProfile.Source, host: NetworkHost, fields: [String: String]) {
        var values = fields.filter { !$0.value.isEmpty && $0.value != "(nil)" }
        if source == .bonjour || source == .saved {
            values = (observations[host.id]?[source]?.fields ?? [:]).merging(values) { _, new in new }
        }
        observations[host.id, default: [:]][source] = .init(source: source, date: Date(), fields: values)
    }

    // MARK: - Build Profile Without Credentials or Mount URLs
    func profile(for host: NetworkHost) -> NetworkDeviceProfile {
        let sources = observations[host.id] ?? [:]
        var entries = sources.values.sorted { $0.source.rawValue < $1.source.rawValue }
        let addresses = Set((entries.compactMap { $0.fields["IPv4"] } + [host.hostName]).map { $0.lowercased() })
        if let visit = visits.first(where: { addresses.contains($0.host) }) {
            entries.append(.init(source: .history, date: visit.date, fields: ["Protocol": visit.scheme, "Last directory": visit.path]))
        }
        let status = NetworkDeviceProfile.status(host, sources: Set(sources.keys), cached: cachedIDs.contains(host.id))
        return .init(name: host.hostDisplayName, status: status, observations: entries)
    }
}
