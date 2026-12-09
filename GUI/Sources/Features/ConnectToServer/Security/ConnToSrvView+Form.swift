//
//  ConnToSrvrView+Form.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 07.04.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//

import AppKit
import SwiftUI

// MARK: - Form Rows
extension ConnToSrvrView {

    var nameRow: some View {
        SettingsRow(
            label: "Name:",
            help: "Bookmark name, or a server URL. Press Return to auto-fill the connection fields.",
            labelWidth: 120
        ) {
            DialogTextField("or paste URL: sftp://user@host:port/path", text: $draft.name)
                .foregroundStyle(Color(nsColor: .textColor))
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: .name)
                .onChange(of: draft.name) { oldValue, newValue in
                    if draft.remoteProtocol != .s3, RemoteServerURLParser.shouldAutoParseNameChange(from: oldValue, to: newValue) {
                        nameWasManuallyEdited = true
                        applyURLParserIfNeeded(newValue, clearName: false, moveFocus: false)
                        return
                    }
                    if !newValue.isEmpty {
                        nameWasManuallyEdited = true
                    }
                }
                .onSubmit {
                    if draft.remoteProtocol != .s3 { applyURLParserIfNeeded(draft.name, clearName: false) }
                }
        }
    }

    var protocolRow: some View {
        SettingsRow(label: "Protocol:", help: "Connection protocol", labelWidth: 120) {
            Picker("", selection: Binding(get: { draft.remoteProtocol }, set: selectProtocol)) {
                ForEach(RemoteProtocol.allCases) { proto in
                    Text(proto.rawValue).tag(proto)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .onChange(of: draft.remoteProtocol) { _, newProto in
                if shouldReplacePortForProtocolChange {
                    draft.port = newProto.defaultPort
                }
            }
        }
    }

    var hostRow: some View {
        SettingsRow(label: "Host:", help: "Hostname, IP, or paste full URL/connection string", labelWidth: 120) {
            DialogTextField(draft.remoteProtocol == .s3 ? "https://s3.us-east-1.amazonaws.com" : "host  or  user@host:port  or  https://host/dav/", text: $draft.host)
                .foregroundStyle(Color(nsColor: .textColor))
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: .host)
                .onChange(of: draft.host) { _, newValue in
                    handleHostChanged(newValue)
                }
                .onSubmit {
                    if draft.remoteProtocol == .s3 {
                        applyS3Endpoint()
                    } else if !applyURLParserIfNeeded(draft.host, clearName: false) {
                        draft.host = Self.sanitizeHost(draft.host)
                    }
                }
        }
    }

    var portRow: some View {
        SettingsRow(label: "Port:", help: "Server port number", labelWidth: 120) {
            TextField("", value: $draft.port, formatter: Self.portFormatter)
                .foregroundStyle(Color(nsColor: .textColor))
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: .port)
                .frame(width: 80)
        }
    }

    var remotePathRow: some View {
        SettingsRow(label: draft.remoteProtocol == .s3 ? "Bucket / Prefix:" : "Remote Path:",
                    help: draft.remoteProtocol == .s3 ? "A bucket and optional prefix, for example /backups/photos" : "Initial directory on server",
                    labelWidth: 120) {
            DialogTextField(draft.remoteProtocol == .s3 ? "/bucket/prefix" : "", text: $draft.remotePath)
                .foregroundStyle(Color(nsColor: .textColor))
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: .remotePath)
        }
    }

    // MARK: - S3 signing region
    var s3RegionRow: some View {
        SettingsRow(label: "Region:", help: "Signing region required by the endpoint", labelWidth: 120) {
            DialogTextField("us-east-1", text: Binding(get: { draft.s3Region ?? "" }, set: { draft.s3Region = $0 }))
                .textFieldStyle(.roundedBorder)
        }
    }

    var userRow: some View {
        SettingsRow(label: draft.remoteProtocol == .s3 ? "Access Key ID:" : "User:", help: "Account identifier", labelWidth: 120) {
            DialogTextField("", text: $draft.user)
                .foregroundStyle(Color(nsColor: .textColor))
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: .user)
        }
    }

    var passwordRow: some View {
        SettingsRow(label: draft.remoteProtocol == .s3 ? "Secret Key:" : "Password:",
                    help: draft.remoteProtocol == .s3 ? "S3 secret access key. Keep stores it in Keychain." : "Login password",
                    labelWidth: 120) {
            HStack(spacing: 6) {
                passwordField
                passwordVisibilityButton
                keepPasswordToggle
            }
        }
    }

    @ViewBuilder
    var passwordField: some View {
        if showPassword {
            DialogTextField("", text: $password)
                .id("plain-password-field")
                .foregroundStyle(Color(nsColor: .textColor))
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: .password)
        } else {
            DialogSecureField("", text: $password)
                .id("secure-password-field")
                .foregroundStyle(Color(nsColor: .textColor))
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: .password)
        }
    }

    var passwordVisibilityButton: some View {
        Button {
            let shouldRestoreFocus = focusedField == .password
            showPassword.toggle()
            if shouldRestoreFocus {
                Task { @MainActor in
                    focusedField = .password
                }
            }
        } label: {
            Image(systemName: showPassword ? "eye.slash" : "eye")
                .foregroundStyle(.secondary)
                .frame(width: 20)
        }
        .buttonStyle(.plain)
        .help(showPassword ? "Hide password" : "Show password")
    }

    var keepPasswordToggle: some View {
        Toggle("Keep", isOn: $keepPassword)
            .toggleStyle(.checkbox)
    }

    var authenticateRow: some View {
        SettingsRow(label: "Authenticate:", help: "Authentication method", labelWidth: 120) {
            Picker("", selection: $draft.authType) {
                ForEach(RemoteAuthType.allCases) { auth in
                    Text(auth.rawValue).tag(auth)
                }
            }
            .pickerStyle(.radioGroup)
            .horizontalRadioGroupLayout()
            .labelsHidden()
        }
    }

    var keyPathRow: some View {
        SettingsRow(label: "Key Path:", help: "Path to SSH private key", labelWidth: 120) {
            HStack(spacing: 6) {
                DialogTextField("", text: $draft.privateKeyPath)
                    .foregroundStyle(Color(nsColor: .textColor))
                    .textFieldStyle(.roundedBorder)
                    .focused($focusedField, equals: .keyPath)

                Button("Choose…", action: chooseKeyFile)
                    .controlSize(.small)
            }
        }
    }

    var startupRow: some View {
        SettingsRow(label: "Startup:", help: "Automatically connect when MiMiNavigator starts", labelWidth: 120) {
            Toggle("Connect when app starts", isOn: $draft.connectOnStart)
                .toggleStyle(.checkbox)
        }
    }

    var shouldReplacePortForProtocolChange: Bool {
        draft.port == 0 || RemoteProtocol.allCases.map(\.defaultPort).contains(draft.port)
    }
}
