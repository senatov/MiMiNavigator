import ExternalToolsKit
import FileModelKit
import Foundation

// MARK: - Supergif presets
extension MediaConversionPreset {
    var supergifRate: String? {
        switch self {
        case .gifAutomatic, .gifSupergifBalanced: "1"
        case .gifSupergifDetail: "0.5"
        case .gifSupergifCompact: "2.5"
        default: nil
        }
    }

    var supergifStatus: String? {
        guard supergifRate != nil else { return nil }
        guard ConversionTool.ffmpeg.isAvailable else { return "FFmpeg required" }
        if ExternalToolCatalog.supergif.isInstalled && ExternalToolCatalog.ffprobe.isInstalled {
            return "Supergif + FFmpeg • clips up to 30 s"
        }
        if self == .gifAutomatic {
            return ConversionTool.gifski.isAvailable ? "gifski + FFmpeg" : "FFmpeg palette"
        }
        return "Supergif and ffprobe required • Settings → External Tools"
    }
}

// MARK: - Short video GIF conversion
@MainActor
extension MediaConversionService {
    // MARK: - Resolve prerequisite tool
    func resolvedTool(
        sourceFormat: MediaFormat,
        targetFormat: MediaFormat,
        preset: MediaConversionPreset?
    ) -> ConversionTool {
        if sourceFormat == .tgs || sourceFormat == .json {
            return MediaFormat.requiredTool(from: sourceFormat, to: targetFormat)
        }
        return preset?.requiredTool ?? MediaFormat.requiredTool(from: sourceFormat, to: targetFormat)
    }

    // MARK: - Select encoder without prompting for optional tools in automatic mode
    func runVideoGIF(source: URL, target: URL, format: MediaFormat, preset: MediaConversionPreset,
                     options: MediaConversionOptions, panel: ProgressPanel) async throws {
        let automatic = preset == .gifAutomatic
        if !automatic {
            guard await ExternalToolDoctor.shared.ensureReady(toolID: ExternalToolCatalog.supergif.id, context: preset.title)
            else { throw CancellationError() }
        }
        if let path = ExternalToolCatalog.supergif.resolvedPath, let rate = preset.supergifRate {
            let duration = await probeDuration(of: source, panel: panel)
            let remaining = duration.map { $0 - (options.clipStartSeconds ?? 0) }
            let length = [remaining, options.clipDurationSeconds].compactMap { $0 }.min()
            guard phase != .cancelled else { throw CancellationError() }
            if let length, length > 0, length <= 30 {
                do {
                    try await encodeSupergif(path: path, rate: rate, source: source, target: target, options: options, panel: panel)
                    return
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    guard automatic, phase != .cancelled else { throw error }
                    panel.appendLine("Supergif failed: \(error.localizedDescription)")
                    try? FileManager.default.removeItem(at: target)
                }
            } else if !automatic {
                throw ConversionError.unsupportedConversion("Unknown or long video", "Supergif. Select a clip up to 30 seconds or use Automatic")
            } else {
                panel.appendLine("Skipping Supergif: duration unknown or over 30 seconds.")
            }
        }
        guard automatic else { throw ConversionError.writeFailed("Supergif unavailable") }
        if ConversionTool.gifski.isAvailable {
            do {
                try await runGifskiConvert(source: source, target: target, enforceSizeLimit: options.gifSizeLimitEnabled,
                                           clipStartSeconds: options.clipStartSeconds, clipDurationSeconds: options.clipDurationSeconds, panel: panel)
                return
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                guard phase != .cancelled else { throw CancellationError() }
                panel.appendLine("gifski failed: \(error.localizedDescription). Trying FFmpeg.")
                try? FileManager.default.removeItem(at: target)
            }
        }
        try await runFFmpeg(source: source, target: target, sourceFormat: format, targetFormat: .gif,
                            preset: .gifFFmpeg, options: options, panel: panel)
    }

    // MARK: - Prepare a lossless clip only when trimming is requested
    private func encodeSupergif(path: String, rate: String, source: URL, target: URL,
                                options: MediaConversionOptions, panel: ProgressPanel) async throws {
        var input = source
        let clip = FileManager.default.temporaryDirectory.appendingPathComponent("mimi-\(UUID().uuidString).mkv")
        defer { try? FileManager.default.removeItem(at: clip) }
        if options.clipStartSeconds != nil || options.clipDurationSeconds != nil {
            var args = Self.ffmpegBannerArguments
            if let start = options.clipStartSeconds { args += ["-ss", String(start)] }
            args += ["-i", source.path]
            if let length = options.clipDurationSeconds { args += ["-t", String(length)] }
            args += ["-map", "0:v:0", "-an", "-vf", "fps=20,scale=600:-1:flags=lanczos", "-c:v", "ffv1", clip.path]
            try await runProcess(executablePath: ConversionTool.ffmpegPath, arguments: args, panel: panel)
            input = clip
        }
        let compact = rate == "2.5" ? "4" : "2.5"
        let passes = [(rate, 600, 20), (compact, 600, 20), (compact, 400, 20), (compact, 400, 10)]
        for (index, pass) in passes.enumerated() {
            let (compression, width, fps) = pass
            if index > 0 { try FileManager.default.removeItem(at: target) }
            let args = ["--width", String(width), "--fps", String(fps), "--rate", compression, input.path, target.path]
            try await runProcess(executablePath: path, arguments: args, panel: panel)
            guard let bytes = try target.resourceValues(forKeys: [.fileSizeKey]).fileSize, bytes > 0 else {
                throw ConversionError.writeFailed("Empty Supergif output")
            }
            guard options.gifSizeLimitEnabled, GifSizeGuard.exceedsLimit(target) else { return }
            if index == 0 {
                switch await requestOversizedGIFDecision(size: GifSizeGuard.fileSizeMB(target)) {
                case .keep:
                    approvedOversizedGIFTargets.insert(target.path)
                    return
                case .cancel: throw CancellationError()
                case .reduce: break
                }
            }
        }
        try await reduceExistingGIFToLimit(target: target, panel: panel)
    }
}
