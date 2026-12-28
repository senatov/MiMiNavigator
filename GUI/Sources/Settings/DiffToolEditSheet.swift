import AppKit
import SwiftUI

// MARK: - Add / Edit Sheet

struct DiffToolEditSheet: View {

    let tool:   DiffTool?
    let onSave: (DiffTool) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var name:      String
    @State private var appPath:   String
    @State private var arguments: String
    @State private var scope:     DiffToolScope

    init(tool: DiffTool?, onSave: @escaping (DiffTool) -> Void) {
        self.tool = tool; self.onSave = onSave
        _name      = State(initialValue: tool?.name      ?? "")
        _appPath   = State(initialValue: tool?.appPath   ?? "")
        _arguments = State(initialValue: tool?.arguments ?? #""%left" "%right""#)
        _scope     = State(initialValue: tool?.scope     ?? .both)
    }

    private var pathExists: Bool { FileManager.default.fileExists(atPath: appPath) }
    private var isValid: Bool    { !name.trimmedConfigurationInput.isEmpty && !appPath.trimmedConfigurationInput.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {

            Text(tool == nil ? "Add Diff Tool" : "Edit Diff Tool")
                .font(.headline)

            labeledField("Name:", placeholder: "e.g. Beyond Compare", text: $name)

            VStack(alignment: .leading, spacing: 4) {
                Text("Application or binary:").font(.system(size: 12)).foregroundStyle(SettingsVisualStyle.secondaryText)
                HStack(spacing: 8) {
                    DialogTextField("/Applications/MyTool.app", text: $appPath)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                    Button("Browse…") { browse() }.controlSize(.small)
                }
                if !appPath.isEmpty {
                    HStack(spacing: 5) {
                        Image(systemName: pathExists ? "checkmark.circle.fill" : "xmark.circle")
                            .font(.system(size: 11))
                            .foregroundStyle(pathExists ? Color.green : Color.orange)
                        Text(pathExists ? "Found on disk" : "Not found at this path")
                            .font(.system(size: 11))
                            .foregroundStyle(pathExists ? Color.secondary : Color.orange)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Arguments  (use %left and %right):")
                    .font(.system(size: 12)).foregroundStyle(SettingsVisualStyle.secondaryText)
                DialogTextField(#""%left" "%right""#, text: $arguments)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                Text(#"Example: --nosplash "%left" "%right""#)
                    .font(.system(size: 11)).foregroundStyle(.tertiary)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Supports:").font(.system(size: 12)).foregroundStyle(SettingsVisualStyle.secondaryText)
                Picker("", selection: $scope) {
                    ForEach(DiffToolScope.allCases) { s in Text(s.label).tag(s) }
                }
                .pickerStyle(.segmented).labelsHidden()
            }

            Divider()

            HStack {
                Spacer()
                DownToolbarButtonView(title: "Cancel", systemImage: "xmark") { dismiss() }
                    .keyboardShortcut(.escape)
                DownToolbarButtonView(title: tool == nil ? "Add" : "Save", systemImage: tool == nil ? "plus" : "checkmark") {
                    onSave(DiffTool(
                        id:        tool?.id ?? UUID().uuidString,
                        name:      name.trimmedConfigurationInput,
                        appPath:   appPath.trimmedConfigurationInput,
                        arguments: arguments.trimmedConfigurationInput,
                        scope:     scope,
                        isBuiltIn: tool?.isBuiltIn ?? false,
                        isEnabled: tool?.isEnabled ?? true
                    ))
                    dismiss()
                }
                .keyboardShortcut(.return)
                .disabled(!isValid)
            }
        }
        .padding(24)
        .frame(width: 460)
    }

    private func labeledField(_ label: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 12)).foregroundStyle(SettingsVisualStyle.secondaryText)
            DialogTextField(placeholder, text: text).textFieldStyle(.roundedBorder)
        }
    }

    private func browse() {
        Task { @MainActor in
            let panel = NSOpenPanel()
            panel.canChooseFiles = true
            panel.canChooseDirectories = false
            panel.allowedContentTypes = [.unixExecutable, .application]
            panel.message = "Choose a diff tool executable or .app bundle"
            panel.prompt = "Select"
            guard await SystemPanelPresenter.response(for: panel) == .OK, let url = panel.url else { return }
            appPath = url.path
            if name.isEmpty { name = url.deletingPathExtension().lastPathComponent }
        }
    }
}
