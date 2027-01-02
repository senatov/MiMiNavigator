import SwiftUI

// MARK: - Archive verification preferences
extension UserPreferences {
    func archiveVerification(for format: ArchiveFormat) -> ArchiveVerification {
        switch snapshot.archiveVerifiers?[format.rawValue] {
        case nil: .automatic
        case "7z": .sevenZip
        case let path?: .custom(path)
        }
    }
}

// MARK: - Verification after packing
struct ArchiveVerificationSettings: View {
    @State private var prefs = UserPreferences.shared
    @State private var format = ArchiveFormat.zip
    private static let formats = ArchiveFormat.allCases.filter { $0 != .sevenZipGeneric }

    var body: some View {
        SettingsGroupBox {
            VStack(alignment: .leading, spacing: 9) {
                Text(String(localized: "Verify after packing", comment: "Archive verification settings heading"))
                    .font(.system(size: 13, weight: .semibold))
                Text(String(localized: "Every archive is tested in the background before replacing an archive or moving originals to the Trash.", comment: "Mandatory verification policy"))
                    .font(.callout).foregroundStyle(.secondary)
                HStack {
                    Picker(String(localized: "Format", comment: "Archive verification format"), selection: $format) {
                        ForEach(Self.formats) { item in
                            Text(item.fileExtension).tag(item)
                        }
                    }
                    .frame(width: 155)
                    Picker(String(localized: "Verification", comment: "Archive verification tool"), selection: selection) {
                        Text(String(localized: "Standard test", comment: "Use the default archive test")).tag("default")
                        if format != .sevenZip {
                            Text(String(localized: "Standard + 7-Zip", comment: "Additional independent 7-Zip test")).tag("7z")
                        }
                        Text(String(localized: "Standard + custom tool", comment: "Additional custom archive test")).tag("custom")
                    }
                }
                if case .custom(let path) = prefs.archiveVerification(for: format) {
                    HStack {
                        Text(path.isEmpty ? String(localized: "No verifier selected", comment: "Missing custom verifier") : path)
                            .font(.system(.callout, design: .monospaced))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                            .help(path)
                        Button(String(localized: "Choose…", comment: "Select archive verifier"), action: choose)
                    }
                    Text(String(localized: "The tool receives the archive path as its only argument. Exit code 0 means success. No password is passed.", comment: "Custom verifier contract"))
                        .font(.caption).foregroundStyle(.secondary)
                    if !isExecutable(path) {
                        Text(String(localized: "Choose an executable before packing this format.", comment: "Invalid archive verifier"))
                            .foregroundStyle(.orange)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Per-format selection
    private var selection: Binding<String> {
        Binding {
            switch prefs.archiveVerification(for: format) {
            case .automatic: "default"
            case .sevenZip: "7z"
            case .custom: "custom"
            @unknown default: "default"
            }
        } set: { value in
            save(value == "default" ? nil : value == "7z" ? "7z" : "")
        }
    }

    // MARK: - Persist through the preferences snapshot
    private func save(_ value: String?) {
        var tools = prefs.snapshot.archiveVerifiers ?? [:]
        tools[format.rawValue] = value
        prefs.snapshot.archiveVerifiers = tools
    }

    // MARK: - Reject directories even if they have search permission
    private func isExecutable(_ path: String) -> Bool {
        var directory = ObjCBool(false)
        return path.hasPrefix("/") && FileManager.default.fileExists(atPath: path, isDirectory: &directory)
            && !directory.boolValue && FileManager.default.isExecutableFile(atPath: path)
    }

    // MARK: - Select an executable
    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.showsHiddenFiles = true
        if panel.runModal() == .OK, let url = panel.url { save(url.path) }
    }
}
