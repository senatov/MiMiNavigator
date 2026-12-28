import AppKit
import ExternalToolsKit
import SwiftUI

// MARK: - One installation per Homebrew formula
struct ToolSetupItem: Identifiable {
    let tool: ExternalTool
    let name: String
    var id: String { tool.brewFormula ?? tool.id }

    // MARK: - Group missing executables in catalog order
    static func missing(from tools: [ExternalTool] = ExternalToolCatalog.optionalTools, failed: Set<String> = []) -> [Self] {
        var seen = Set<String>()
        return tools.compactMap { tool in
            let key = tool.brewFormula ?? tool.id
            guard !tool.isSystemTool, !tool.isInstalled || failed.contains(key) else { return nil }
            guard seen.insert(key).inserted else { return nil }
            return Self(tool: tool, name: key == "ffmpeg" ? "FFmpeg + ffprobe" : tool.name)
        }
    }
}

// MARK: - Optional external tools
struct ExternalToolSetup: View {
    static let shownKey = "ExternalTools.setupShown"
    @Environment(\.dismiss) private var dismiss
    @State private var doctor = ExternalToolDoctor.shared
    @State private var items: [ToolSetupItem] = []
    @State private var brew: String?
    private let tools: [ExternalTool]
    private let purpose: String?
    private let homebrew: ExternalTool
    private let installer: @MainActor (ExternalTool) async -> String?
    @State private var accessIssue: String?
    @State private var installing: String?
    @State private var failures: [String: String] = [:]
    private var busy: Bool { installing != nil || doctor.isRepairing || doctor.isChecking }

    // MARK: - Setup inventory
    init(tools: [ExternalTool] = ExternalToolCatalog.optionalTools,
         purpose: String? = nil,
         homebrew: ExternalTool = ExternalToolCatalog.brew,
         installer: @escaping @MainActor (ExternalTool) async -> String? = { await ExternalToolDoctor.shared.installMissing($0) }) {
        self.installer = installer
        self.tools = tools
        self.purpose = purpose
        self.homebrew = homebrew
        _items = State(initialValue: ToolSetupItem.missing(from: tools))
        _brew = State(initialValue: homebrew.resolvedPath)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Set Up External Tools", systemImage: "wrench.and.screwdriver")
                    .font(.title2.bold())
                Spacer()
                if !items.isEmpty {
                    Text("\(items.count) missing").foregroundStyle(.secondary)
                }
            }
            if let purpose {
                Text(purpose).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Choose the features you need. Browsing files, ZIP and TAR already work. You can return here in Settings → External Tools.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            if items.isEmpty {
                Label("All optional tools are available.", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                if items.contains(where: { $0.tool.brewFormula != nil }) {
                    brewInstructions
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(items) { item in
                            ToolSetupRow(item: item, canInstall: brew != nil && accessIssue == nil,
                                         failure: failures[item.id], installing: installing == item.id) {
                                Task { await install([item]) }
                            }
                            .disabled(busy)
                            Divider()
                        }
                    }
                    .padding(12)
                }
                .frame(height: 300)
                .background(.background, in: RoundedRectangle(cornerRadius: 10))
            }
            HStack {
                Button("Re-check") {
                    failures.removeAll()
                    refresh()
                }
                if brew != nil, accessIssue == nil, items.contains(where: { $0.tool.brewFormula != nil }) {
                    Button("Install All via Homebrew") {
                        Task { await install(items.filter { $0.tool.brewFormula != nil }) }
                    }
                }
                Spacer()
                if let installing {
                    Text("Installing \(installing)…").font(.caption).lineLimit(1)
                }
                Button(items.isEmpty ? "Done" : "Continue") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .disabled(busy)
        }
        .padding(22)
        .frame(width: 600)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { refresh() }
        .interactiveDismissDisabled(busy)
    }

    // MARK: - Homebrew access and manual instructions
    @ViewBuilder private var brewInstructions: some View {
        if brew == nil {
            Text("Install Homebrew first using the official links below. Finish the installation steps, then click Re-check.")
                .font(.callout)
            HStack {
                #if arch(arm64)
                if let url = URL(string: "https://github.com/Homebrew/brew/releases/latest") {
                    Link("Get Homebrew (.pkg)", destination: url)
                        .buttonStyle(.borderedProminent)
                }
                #endif
                if let url = URL(string: "https://brew.sh/") {
                    Link("Homebrew instructions", destination: url)
                }
            }
        } else if let accessIssue {
            Label(accessIssue, systemImage: "exclamationmark.triangle")
                .font(.callout).fixedSize(horizontal: false, vertical: true)
        } else {
            Text("Install buttons use Homebrew. For manual installation, copy a command into Terminal and click Re-check.")
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    // MARK: - Recheck after installing Homebrew or individual tools
    private func refresh() {
        ExternalToolRegistry.shared.refreshAll(force: true)
        brew = homebrew.resolvedPath
        accessIssue = brew.flatMap { HomebrewAccess.issue(for: $0) }
        items = ToolSetupItem.missing(from: tools, failed: Set(failures.keys))
    }

    // MARK: - Install only after a user action
    private func install(_ selection: [ToolSetupItem]) async {
        guard !busy else { return }
        defer { installing = nil }
        for item in selection where !item.tool.isInstalled || failures[item.id] != nil {
            installing = item.id
            failures[item.id] = await installer(item.tool)
            refresh()
        }
    }
}

// MARK: - Missing tool and manual alternative
private struct ToolSetupRow: View {
    let item: ToolSetupItem
    let canInstall: Bool
    let failure: String?
    let installing: Bool
    let install: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name).fontWeight(.semibold)
                    Text(item.tool.purpose).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if installing {
                    ProgressView().controlSize(.small)
                    Text("Installing…")
                } else if item.tool.brewFormula != nil {
                    if canInstall {
                        Button("Install", action: install)
                            .accessibilityLabel("Install \(item.name)")
                    }
                } else if let website = item.tool.websiteURL, let url = URL(string: website) {
                    Link("Get \(item.name)", destination: url).buttonStyle(.bordered)
                }
            }
            if let failure {
                Text("Installation failed. Try the command in Terminal, then click Re-check.\n\(failure)")
                    .font(.caption).textSelection(.enabled)
            }
            if item.tool.brewFormula != nil {
                let command = item.tool.installHint
                HStack {
                    Text(command).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(command, forType: .string)
                    }
                    .controlSize(.small)
                    .accessibilityLabel("Copy \(item.name) install command")
                    if item.tool.installCommand != nil, let website = item.tool.websiteURL, let url = URL(string: website) {
                        Link("Download", destination: url)
                            .accessibilityLabel("Download \(item.name)")
                    }
                }
            } else {
                Text("Download the macOS tools from RARLAB. Put the executable in ~/.local/bin and click Re-check.")
                    .font(.caption).textSelection(.enabled)
            }
        }
    }
}
