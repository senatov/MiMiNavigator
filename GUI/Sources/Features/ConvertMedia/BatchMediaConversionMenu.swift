import FileModelKit
import SwiftUI

// MARK: - Batch media conversion menu
@MainActor
struct BatchMediaConversionMenu: View {
    let files: [CustomFile]
    let appState: AppState

    // MARK: - Body
    var body: some View {
        let presets = Self.presets(for: files)
        if !presets.isEmpty {
            Menu(contextTitle: "Convert Selected Media…", systemImage: "arrow.triangle.2.circlepath") {
                ForEach(presets) { preset in
                    Button(contextTitle: preset.targetFormat.displayName, systemImage: preset.systemImage) {
                        Task {
                            await CntMenuCoord.shared.performBatchMediaConversion(files: files, preset: preset, appState: appState)
                        }
                    }
                }
            }
            .disabled(CntMenuCoord.shared.isProcessing)
        }
    }

    // MARK: - Find conversion targets for a homogeneous local selection
    static func presets(for files: [CustomFile]) -> [MediaConversionPreset] {
        guard files.count > 1, let first = files.first else { return [] }
        let fileExtension = first.urlValue.pathExtension.lowercased()
        guard let format = MediaFormat.from(extension: fileExtension), format != .tgs, format != .json,
              files.allSatisfy({
                  $0.urlValue.isFileURL && !$0.isDirectory && !$0.isSymbolicDirectory && !$0.isParentEntry
                      && $0.urlValue.pathExtension.lowercased() == fileExtension
              }) else { return [] }
        var seen = Set<MediaFormat>([format])
        return MediaConversionPreset.presets(for: format).filter { preset in
            let target = preset.targetFormat
            if target == .gif { return preset == .gifAutomatic && format.isVideo }
            guard target != .bmp, target != .png || format.isImage else { return false }
            return seen.insert(target).inserted
        }
    }
}
