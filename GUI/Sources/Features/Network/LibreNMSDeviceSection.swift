// LibreNMSDeviceSection.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.

import SwiftUI

// MARK: - LibreNMSDeviceSection
struct LibreNMSDeviceSection: View {
    let ip: String
    let hostname: String
    @Binding var observation: NetworkDeviceProfile.Observation?
    @State private var result: Result<MonitoredDevice?, Error>?
    @State private var isConfigured = false

    // MARK: - MonitoredDevice
    private struct MonitoredDevice {
        let device: LibreNMSClient.Device
        let server: URL

        var status: String {
            if device.disabled == 1 { return "Monitoring disabled" }
            switch device.status {
                case 0: return "Down"
                case 1: return "Up"
                default: return "Unknown"
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if isConfigured {
                Text("LibreNMS")
                    .font(.caption.weight(.semibold))
                switch result {
                    case .none:
                        ProgressView()
                            .controlSize(.small)
                            .accessibilityLabel("Loading LibreNMS status")
                    case .success(nil):
                        Text("No matching device in LibreNMS.")
                    case .success(.some(let match)):
                        Text(match.status)
                        if let os = match.device.os, !os.isEmpty { Text("OS: \(os)") }
                        if let hardware = match.device.hardware, !hardware.isEmpty { Text(hardware) }
                        if let lastPolled = match.device.lastPolled, !lastPolled.isEmpty {
                            if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(lastPolled) {
                                Text("Last polled: \(date.formatted(date: .abbreviated, time: .standard))")
                                    .foregroundStyle(.secondary)
                            } else {
                                Text("Last polled: \(lastPolled)")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        if let id = match.device.deviceID, id > 0 {
                            Link("Open in LibreNMS", destination: match.server.appending(path: "device/\(id)"))
                        }
                    case .failure(let error):
                        Text(error.localizedDescription)
                            .foregroundStyle(.secondary)
                }
            }
        }
        .font(.caption)
        .padding(.horizontal, isConfigured ? 22 : 0)
        .padding(.bottom, isConfigured ? 10 : 0)
        .task(id: [ip, hostname]) { await load() }
    }

    // MARK: - Load monitoring status
    private func load() async {
        observation = nil
        result = nil
        isConfigured = false
        do {
            guard let configuration = try LibreNMSConfiguration.load() else { return }
            isConfigured = true
            let device = try await LibreNMSClient(configuration: configuration).device(ip: ip, hostname: hostname)
            try Task.checkCancellation()
            let match = device.map { MonitoredDevice(device: $0, server: configuration.server) }
            if let match {
                let fields = ["Status": match.status, "OS": match.device.os, "Hardware": match.device.hardware,
                              "Last polled": match.device.lastPolled]
                observation = .init(source: .monitoring, date: Date(), fields: fields.compactMapValues { $0 })
            }
            result = .success(match)
        } catch {
            guard !Task.isCancelled else { return }
            isConfigured = true
            result = .failure(error)
        }
    }
}
