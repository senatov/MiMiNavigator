import AppKit
import NetworkKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Device Information
struct NetworkDeviceInfoPopup: View {
    @Environment(\.dismiss) private var dismiss
    let host: NetworkHost
    let profile: NetworkDeviceProfile
    let connect: () -> Void
    @State private var monitoring: NetworkDeviceProfile.Observation?
    @State private var details: [DeviceInfoEntry] = []
    @State private var revision = 0
    @State private var message = ""
    @State private var imported: NetworkDeviceProfile.Observation?

    private var report: NetworkDeviceProfile {
        .init(name: profile.name, status: profile.status, observations: profile.observations + [imported, monitoring].compactMap { $0 })
    }

    // MARK: - Body
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: host.profileSymbol).font(.title).foregroundStyle(.tint)
                VStack(alignment: .leading) {
                    Text(report.name).font(.headline).lineLimit(1)
                    Text(host.deviceClass.label.isEmpty ? host.nodeTypeLabel : host.deviceClass.label)
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(report.status).font(.caption.bold())
                    .foregroundStyle(report.status == "Online" ? Color.green : Color.secondary)
            }
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(report.observations.filter { $0.source != .monitoring }) { observation in
                        DeviceSourceSection(observation: observation)
                    }
                    ForEach(details) { entry in
                        LabeledContent(entry.label, value: entry.value)
                    }
                    LibreNMSDeviceSection(ip: host.hostIP, hostname: host.hostName, observation: $monitoring).id(revision)
                }
                .font(.callout)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 360)
            .fixedSize(horizontal: false, vertical: true)
            if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.secondary) }
            let servers = RemoteServerStore.shared.servers.filter { $0.host.caseInsensitiveCompare(host.hostName) == .orderedSame }
            if !servers.isEmpty {
                Menu("Connect to Server…") {
                    ForEach(servers) { server in
                        Button("\(server.displayName) (\(server.remoteProtocol.rawValue))…") {
                            dismiss()
                            ConnectToServerCoordinator.shared.openWithFocus(serverID: server.id, field: "host")
                        }
                    }
                }
            }
            Divider()
            HStack {
                Button("Refresh", systemImage: "arrow.clockwise") { revision += 1 }
                    .labelStyle(.iconOnly).help("Refresh selected device details")
                Button("Copy Details") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(report.text, forType: .string)
                    message = "Profile copied"
                }
                Menu("File") {
                    Button("Export JSON…", action: export)
                    Button("Import Inventory XML…", action: importInventory)
                }.fixedSize()
                Spacer()
                if host.canShowShares {
                    Button("Show Shares", action: connect).buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(16)
        .frame(width: 420)
        .task(id: revision) {
            message = "Refreshing details…"
            let entries = await NetworkDeviceInfoLoader(host: host).load()
            guard !Task.isCancelled else { return }
            details = entries
            message = ""
        }
    }

    // MARK: - Export Profile
    private func export() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "Device Profile.json"
        let snapshot = report
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do { try snapshot.json().write(to: url, options: .atomic) }
            catch { NSApp.presentError(error) }
        }
    }

    // MARK: - Import Existing Inventory
    private func importInventory() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.xml]
        panel.allowsMultipleSelection = false
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task {
                do {
                    let entry = try await DeviceInventory.read(url, address: host.hostIP, mac: host.macAddress)
                    imported = entry
                    message = entry == nil ? "No matching device in this inventory." : "Imported for this view only."
                } catch { message = error.localizedDescription }
            }
        }
    }
}

// MARK: - Device Source Section
private struct DeviceSourceSection: View {
    let observation: NetworkDeviceProfile.Observation

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(observation.source.rawValue).fontWeight(.semibold)
                Spacer()
                Text(observation.date, format: .dateTime.month().day().hour().minute().second())
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(observation.fields.keys.sorted(), id: \.self) { key in
                LabeledContent(key, value: observation.fields[key] ?? "")
                    .multilineTextAlignment(.trailing)
            }
        }
        .padding(10)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }
}
