// RemoteConnectionsPopoverView.swift
// MiMiNavigator
// Copyright © 2026 Senatov. All rights reserved.

import SwiftUI

// MARK: - Remote Connections Popover View
struct RemoteConnectionsPopoverView: View {
    let servers: [RemoteServer]
    let isConnected: (RemoteServer) -> Bool
    let onOpen: (RemoteServer) -> Void
    let onConnect: (RemoteServer) -> Void
    let onDisconnect: (RemoteServer) -> Void
    let onManage: () -> Void

    // MARK: - Body
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Servers")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
            if servers.isEmpty {
                Text("No servers configured")
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
            } else {
                ForEach(servers) { server in
                    ConnectionRow(server: server, connected: isConnected(server), onOpen: onOpen, onConnect: onConnect, onDisconnect: onDisconnect)
                }
            }
            Divider()
            Button(action: onManage) {
                Label("Manage Connections…", systemImage: "slider.horizontal.3")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
        }
        .padding(8)
        .frame(minWidth: 280)
    }

}

// MARK: - Connection Row
private struct ConnectionRow: View {
    let server: RemoteServer
    let connected: Bool
    let onOpen: (RemoteServer) -> Void
    let onConnect: (RemoteServer) -> Void
    let onDisconnect: (RemoteServer) -> Void

    private var failed: Bool {
        !connected && server.lastResult != .none && server.lastResult != .success
    }

    private var status: String {
        if connected { return "Connected" }
        return failed ? "Last attempt failed · \(server.lastResult.rawValue)" : "Disconnected"
    }

    // MARK: - Body
    var body: some View {
        let tint: Color = connected ? .green : failed ? .red : .gray
        let action = connected ? "Disconnect from" : failed ? "Retry connection to" : "Connect to"
        let hint = "\(action) \(server.displayName)"
        HStack(spacing: 10) {
            Button {
                if connected { onOpen(server) } else { onConnect(server) }
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: connected ? "checkmark" : failed ? "exclamationmark" : "minus")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.35), radius: 1, y: 1)
                        .frame(width: 21, height: 21)
                        .background(tint.gradient, in: Circle())
                        .overlay(Circle().strokeBorder(.white.opacity(0.35)))
                        .shadow(color: tint.opacity(0.38), radius: 2, y: 1)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(server.displayName).fontWeight(.medium)
                        Text("\(server.remoteProtocol.rawValue) · \(status)")
                            .font(.caption)
                            .foregroundStyle(failed ? Color.red : Color.secondary)
                    }
                    .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .help(connected ? "Open in active panel" : hint)
            Button {
                if connected { onDisconnect(server) } else { onConnect(server) }
            } label: {
                Image(systemName: connected ? "power" : failed ? "arrow.clockwise" : "link")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 36, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ConnectionActionStyle(tint: connected ? .red : .blue))
            .help(hint)
            .accessibilityLabel(hint)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }
}

// MARK: - Connection Action Style
private struct ConnectionActionStyle: ButtonStyle {
    let tint: Color
    @State private var hovered = false

    // MARK: - Button Surface
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        return configuration.label
            .foregroundStyle(hovered || configuration.isPressed ? .white : tint)
            .background(tint.gradient.opacity(hovered || configuration.isPressed ? 1 : 0.14), in: shape)
            .overlay(shape.strokeBorder(tint.opacity(0.45)))
            .shadow(color: .black.opacity(configuration.isPressed ? 0 : 0.16), radius: 1, y: 1)
            .offset(y: configuration.isPressed ? 1 : 0)
            .onHover { hovered = $0 }
    }
}
