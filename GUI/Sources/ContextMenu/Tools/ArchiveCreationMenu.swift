import ArchiveKit
import FileModelKit
import SwiftUI

// MARK: - Archive Creation Choices
@MainActor
struct ArchiveCreationChoices {
    let formats: [ArchiveFormat]
    let preferred: ArchiveFormat
    let recent: ArchiveFormat

    // MARK: - Build Choices
    init(files: [CustomFile]) {
        let single = files.count == 1 && !files[0].isDirectory && !files[0].isSymbolicDirectory && !files[0].urlValue.hasDirectoryPath
        let available = ArchiveFormat.availableFormats.filter { single || !$0.isSingleCompressedFile }
        let configured = ArchiveFormat(rawValue: UserPreferences.shared.snapshot.archiveDefaultFormat) ?? .zip
        let preferred = available.contains(configured) ? configured : .zip
        let recent = ArchivePreferencesStore.shared.lastFormat
        let priority = recent == preferred || !available.contains(recent) ? [preferred] : [recent, preferred]
        let remaining = available.filter { !priority.contains($0) }.sorted {
            if $0.isSingleCompressedFile != $1.isSingleCompressedFile { return !$0.isSingleCompressedFile }
            return $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
        }
        self.formats = priority + remaining
        self.preferred = preferred
        self.recent = recent
    }

    // MARK: - Format Label
    func title(_ format: ArchiveFormat) -> String {
        let suffix = format == preferred ? " (Default)" : format == recent ? " (Last Used)" : ""
        return format.displayName + suffix + "…"
    }
}

// MARK: - Archive Creation Menu
struct ArchiveCreationMenu: View {
    @Environment(AppState.self) private var state
    let files: [CustomFile]
    let panel: FavPanelSide

    var body: some View {
        let choices = ArchiveCreationChoices(files: files)
        let primary = choices.formats.filter { $0 == .zip || $0 == .sevenZip || $0 == choices.preferred || $0 == choices.recent }
        let others = choices.formats.filter { !primary.contains($0) }
        ForEach(primary) { format in
            Button(contextTitle: "Create " + choices.title(format), systemImage: format.icon) { present(format) }
        }
        if !others.isEmpty {
            Menu(contextTitle: "Other Formats", systemImage: "archivebox") {
                ForEach(others) { format in
                    Button(contextTitle: choices.title(format), systemImage: format.icon) { present(format) }
                }
            }
        }
    }

    // MARK: - Present Archive Options
    private func present(_ format: ArchiveFormat) {
        log.info("[Pack] menu format=\(format.rawValue) count=\(files.count) panel=\(panel)")
        PackDialogCoordinator.shared.open(mode: .pack, files: files, sourcePanel: panel, appState: state, initialFormat: format) {
            name, selected, destination, delete, level, password in
            Task {
                await CntMenuCoord.shared.performPack(
                    files: files, archiveName: name, format: selected, destination: destination,
                    deleteSource: delete, compressionLevel: level, password: password, appState: state
                )
            }
        }
    }
}
