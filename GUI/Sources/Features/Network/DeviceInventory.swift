import Foundation

// MARK: - Offline Inventory Identity Import
nonisolated enum DeviceInventory {
    // MARK: - Read Only the Selected Device
    @concurrent
    static func read(_ url: URL, address: String, mac: String?) async throws -> NetworkDeviceProfile.Observation? {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let limit = 8 * 1024 * 1024
        guard let data = try file.read(upToCount: limit + 1), data.count <= limit,
              let xml = String(data: data, encoding: .utf8), !xml.contains("<!ENTITY"), !xml.contains("\0") else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let document = try XMLDocument(data: data, options: [.nodeLoadExternalEntitiesNever])
        guard let root = document.rootElement(), root.name == "nmaprun" else { throw CocoaError(.fileReadCorruptFile) }
        for item in root.elements(forName: "host") {
            try Task.checkCancellation()
            let addresses = item.elements(forName: "address")
            let ip = addresses.first { $0.attribute(forName: "addrtype")?.stringValue == "ipv4" }?.attribute(forName: "addr")?.stringValue
            let hardware = addresses.first { $0.attribute(forName: "addrtype")?.stringValue == "mac" }
            let identifier = hardware?.attribute(forName: "addr")?.stringValue
            if let mac, let identifier {
                guard !mac.isEmpty, mac.caseInsensitiveCompare(identifier) == .orderedSame else { continue }
            } else {
                guard !address.isEmpty, ip == address else { continue }
            }
            let name = item.elements(forName: "hostnames").first?.elements(forName: "hostname").first?.attribute(forName: "name")?.stringValue
            let fields = ["Hostname": name, "Manufacturer": hardware?.attribute(forName: "vendor")?.stringValue, "IPv4": ip, "MAC": identifier]
            return .init(source: .inventory, date: Date(), fields: fields.compactMapValues { $0 })
        }
        return nil
    }
}
