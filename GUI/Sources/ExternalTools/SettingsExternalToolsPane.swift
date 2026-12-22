// SettingsExternalToolsPane.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 08.04.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Settings pane — shows all external CLI tools with status badges.
//   Green = installed, red = missing + (i) button with install popover.
//   Optional tools shown first, system tools collapsed by default.

import AppKit
import ExternalToolsKit
import SwiftUI


// MARK: - SettingsExternalToolsPane

struct SettingsExternalToolsPane: View {

    @State private var registry = ExternalToolRegistry.shared
    @State private var doctor = ExternalToolDoctor.shared
    @State private var showToolSetup = false
    @State private var showSystemTools = false


    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerSection
            actionSection
            optionalToolsSection
            systemToolsSection
            Spacer(minLength: 0)
        }
        .onAppear { registry.refreshAll(force: true) }
        .sheet(isPresented: $showToolSetup) { ExternalToolSetup() }
    }


    // MARK: - Header

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("External Tools")
                .font(.system(size: 15, weight: .semibold))
            Text("Set up optional tools for archives, media, Git and networking. Check Tools also tests installed programs.")
                .font(.system(size: 12))
                .foregroundStyle(SettingsVisualStyle.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Actions

    private var actionSection: some View {
        HStack(spacing: 8) {
            Button("Set Up Tools…") { showToolSetup = true }
                .disabled(doctor.isChecking || doctor.isRepairing)
            Button {
                Task { await doctor.diagnoseAll() }
            } label: {
                Label("Check Tools", systemImage: "stethoscope")
            }
            .disabled(doctor.isChecking || doctor.isRepairing)
            Button {
                Task { await doctor.repairMissingAndBrokenTools() }
            } label: {
                Label("Repair Missing", systemImage: "wrench.adjustable")
            }
            .disabled(doctor.isChecking || doctor.isRepairing || !registry.brewAvailable)
            if doctor.isChecking || doctor.isRepairing {
                Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90")
                    .symbolEffect(.pulse, isActive: true)
                    .foregroundStyle(SettingsVisualStyle.secondaryText)
                    .accessibilityLabel("Checking external tools")
            }
            Spacer()
        }
        .controlSize(.small)
    }


    // MARK: - Optional tools (need install)

    private var optionalToolsSection: some View {
        paneGroupBox(title: "Optional Tools") {
            let optional = registry.statuses.filter { !$0.tool.isSystemTool }
            if optional.isEmpty {
                Text("No optional tools registered")
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
                    .padding(.vertical, 8)
            } else {
                VStack(spacing: 0) {
                    ForEach(optional) { status in
                        toolRow(status)
                        if status.id != optional.last?.id {
                            Divider().padding(.leading, 36)
                        }
                    }
                }
            }
        }
    }


    // MARK: - System tools (collapsible)

    private var systemToolsSection: some View {
        paneGroupBox(title: "System Tools") {
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showSystemTools.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: showSystemTools ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                        Text(showSystemTools ? "Hide system tools" : "Show \(systemStatuses.count) system tools")
                            .font(.system(size: 12))
                    }
                    .foregroundStyle(SettingsVisualStyle.secondaryText)
                }
                .buttonStyle(.plain)
                if showSystemTools {
                    VStack(spacing: 0) {
                        ForEach(systemStatuses) { status in
                            toolRow(status)
                            if status.id != systemStatuses.last?.id {
                                Divider().padding(.leading, 36)
                            }
                        }
                    }
                }
            }
        }
    }


    private var systemStatuses: [ToolStatus] {
        registry.statuses.filter { $0.tool.isSystemTool }
    }


    // MARK: - Single tool row

    private func toolRow(_ status: ToolStatus) -> some View {
        HStack(spacing: 10) {
            // Status indicator
            ZStack {
                Circle()
                    .fill(status.isAvailable ? Color.green.opacity(0.15) : Color.red.opacity(0.15))
                    .frame(width: 22, height: 22)
                Image(systemName: status.isAvailable ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(status.isAvailable ? Color.green : Color.red)
            }
            // Info
            VStack(alignment: .leading, spacing: 2) {
                Text(status.tool.name)
                    .font(.system(size: 13, weight: .medium))
                if let path = status.resolvedPath {
                    Text(path)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(SettingsVisualStyle.secondaryText)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    Text(status.tool.purpose)
                        .font(.system(size: 11))
                        .foregroundStyle(SettingsVisualStyle.secondaryText)
                }
            }
            Spacer()
            if let report = doctor.reports[status.id] {
                Text(report.summary)
                    .font(.system(size: 11))
                    .foregroundStyle(report.kind.isUsable ? Color.secondary : Color.orange)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            // (i) button for missing tools
            if !status.isAvailable {
                if !status.tool.isSystemTool {
                    Button(status.tool.brewFormula == nil ? "Download…" : "Install…") {
                        Task { _ = await doctor.ensureReady(toolID: status.id, context: status.tool.purpose) }
                    }
                    .controlSize(.small)
                    .disabled(doctor.isChecking || doctor.isRepairing)
                    .accessibilityLabel("Install \(status.tool.name)")
                }
                ExternalToolInfoButton(tool: status.tool)
            }
            if status.isAvailable, let report = doctor.reports[status.id], !report.kind.isUsable, report.canRepair {
                Button {
                    Task {
                        _ = await doctor.promptRepair(
                            tool: status.tool,
                            report: report,
                            context: status.tool.purpose
                        )
                        await doctor.diagnoseAll()
                    }
                } label: {
                    Image(systemName: "wrench.adjustable")
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .help("Repair \(status.tool.name)")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }


    // MARK: - Group Box

    private func paneGroupBox<C: View>(
        title: String,
        @ViewBuilder content: () -> C
    ) -> some View {
        SettingsGroupBox {
            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                VStack(alignment: .leading, spacing: 0) { content() }
            }
        }
    }
}
