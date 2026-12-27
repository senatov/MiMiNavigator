//
//  MediaInfoPanel.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 22.03.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//  Descr: unified media panel — info, preview, sibling navigation and convert.

import AppKit
import AVFoundation
import AVKit
import FileModelKit
import ImageIO

@MainActor
final class MediaInfoPanel: NSObject, ObservableObject {
    static let shared = MediaInfoPanel()
    static let windowTitle = "Media􀅴 & Convert"

    enum PreviewMode {
        case none
        case image
        case video
    }

    enum PreviewConstants {
        static let iconSize = NSSize(width: 128, height: 128)
    }

    enum LayoutConstants {
        static let panelSize = NSSize(width: 1020, height: 680)
        static let minPanelSize = NSSize(width: 820, height: 540)
        static let frameAutosaveName = "MiMiNavigator.MediaInfoWindow"
    }

    enum PreferenceKeys {
        static let targetFormat = "MediaInfoPanel.targetFormat"
        static let targetPreset = "MediaInfoPanel.targetPreset"
        static let deleteOriginal = "MediaInfoPanel.deleteOriginal"
        static let customOutputDirectory = "MediaInfoPanel.customOutputDirectory"
    }

    static let supportedImageExtensions: Set<String> = [
        "jpg", "jpeg", "png", "gif", "bmp", "tiff", "tif", "heic", "heif", "webp", "ico", "svg",
    ]
    static let supportedVideoExtensions: Set<String> = ["mp4", "mov", "avi", "mkv", "m4v", "wmv", "asf", "flv", "ts", "webm"]
    static let supportedAudioExtensions: Set<String> = ["mp3", "aac", "flac", "wav", "m4a", "ogg", "wma", "aiff", "alac"]
    static let supportedMediaExtensions =
        supportedImageExtensions
        .union(supportedVideoExtensions)
        .union(supportedAudioExtensions)

    var panel: NSPanel?
    private(set) var presentationID = UUID()
    var playerView: AVPlayerView?
    var player: AVPlayer?

    @Published var rawText: String = ""
    @Published var displayTitle: String = windowTitle
    @Published var previewImage: NSImage?
    @Published var previewMode: PreviewMode = .none
    @Published var isAnimatedImagePreview: Bool = false
    @Published var currentVideoURL: URL?
    @Published var currentURL: URL?
    @Published var currentCoordinates: (Double, Double)?
    @Published var targetFormat: MediaFormat = .mp4 {
        didSet { persistPreferences() }
    }
    @Published var targetPreset: MediaConversionPreset = .mp4H264VideoToolbox {
        didSet {
            if targetPreset.targetFormat != .webm { telegramVideoSticker = false }
            if targetPreset.targetFormat != .webp { telegramStaticSticker = false }
            if sourceFormat == targetPreset.targetFormat,
               let sourceName = currentURL?.deletingPathExtension().lastPathComponent,
               outputName == sourceName {
                outputName += "-sticker"
            }
            targetFormat = targetPreset.targetFormat
            persistPreferences()
        }
    }
    @Published var outputName: String = ""
    @Published private(set) var customOutputDirectory: String?
    @Published var availableFormats: [MediaFormat] = []
    @Published var availablePresets: [MediaConversionPreset] = []
    @Published var imageQuality: Double = 0.85
    @Published var preserveImageMetadata = true
    @Published var gifSizeLimitEnabled = true
    @Published var telegramVideoSticker = false
    @Published var telegramStaticSticker = false
    @Published var clipStartText = ""
    @Published var clipDurationText = ""
    @Published var deleteOriginal: Bool = false {
        didSet { persistPreferences() }
    }

    var mediaFiles: [URL] = []
    var currentIndex = 0
    var panelCreated = false
    var currentPanelSide: FavPanelSide = .left
    weak var appState: AppState?

    private override init() {
        super.init()
    }

    func show(
        title: String,
        text: String,
        url: URL? = nil,
        coordinates: (Double, Double)? = nil,
        panelSide: FavPanelSide? = nil,
        appState: AppState? = nil
    ) {
        stopVideoPlayback()
        WindowReplacement.close(panel)
        panel = nil
        panelCreated = false
        presentationID = UUID()
        previewImage = nil
        previewMode = .none
        currentVideoURL = nil
        isAnimatedImagePreview = false
        mediaFiles = []
        currentIndex = 0
        availableFormats = []
        availablePresets = []
        ensurePanelExists()
        displayTitle = title
        rawText = text
        currentURL = url
        currentCoordinates = coordinates ?? MediaInfoCoordinatesParser.extract(from: text)
        self.appState = appState ?? self.appState ?? AppStateProvider.shared
        currentPanelSide = panelSide ?? self.appState?.focusedPanel ?? currentPanelSide

        if let url {
            configureConversionState(for: url)
            loadMediaSiblings(for: url)
            updatePreview(for: url)
            log.debug("[MediaInfoPanel] show file='\(url.lastPathComponent)'")
        }

        positionPanelIfNeeded()
        if let panel {
            WindowPresentationPolicy.presentStandalone(panel)
        }
    }

    func update(title: String, text: String) {
        update(title: title, text: text, coordinates: nil)
    }

    func update(title: String, text: String, coordinates: (Double, Double)?) {
        displayTitle = title
        rawText = text
        currentCoordinates = coordinates ?? MediaInfoCoordinatesParser.extract(from: text)
    }

    // MARK: - Close and Release Preview Resources
    func hide() {
        stopVideoPlayback()
        panel?.close()
    }

    func bringToFront() {
        guard let panel, panel.isVisible else { return }
        WindowPresentationPolicy.raiseStandalone(panel)
    }

    func ensurePanelExists() {
        if panel == nil {
            createPanel()
        }
    }

    func positionPanelIfNeeded() {
        guard !panelCreated, let panel else { return }
        panelCreated = true

        AuxiliaryWindowFramePolicy.restoreOrCenter(
            panel,
            autosaveName: LayoutConstants.frameAutosaveName,
            designedSize: defaultFrame().size
        )
    }

    func refreshText(title: String, text: String) {
        displayTitle = title
        rawText = text
    }

    // MARK: - Resolve the output directory for the current source
    var outputDirectory: URL? {
        if let customOutputDirectory {
            return URL(fileURLWithPath: customOutputDirectory, isDirectory: true)
        }
        return currentURL?.deletingLastPathComponent()
    }

    var outputURL: URL? {
        outputDirectory?
            .appendingPathComponent(outputName)
            .appendingPathExtension(targetPreset.targetFormat.fileExtension)
    }

    var sourceFormat: MediaFormat? {
        guard let currentURL else { return nil }
        return MediaFormat.from(extension: currentURL.pathExtension.lowercased())
    }

    var isConvertible: Bool {
        sourceFormat != nil && !availablePresets.isEmpty
    }

    var isValidConversion: Bool {
        let name = outputName.trimmingCharacters(in: .whitespacesAndNewlines)
        let start = clipStartText.trimmingCharacters(in: .whitespacesAndNewlines)
        let duration = clipDurationText.trimmingCharacters(in: .whitespacesAndNewlines)
        let validStart = start.isEmpty || (Double(start).map { $0.isFinite && $0 >= 0 } ?? false)
        let validDuration = duration.isEmpty || (Double(duration).map { $0.isFinite && $0 > 0 } ?? false)
        return isConvertible && !name.isEmpty && name != "." && name != ".." && !name.contains("/") && validStart && validDuration
    }

    var toolInfo: String {
        if let status = targetPreset.supergifStatus { return status }
        guard let sourceFormat else { return "" }
        let tool = sourceFormat == .tgs || sourceFormat == .json
            ? MediaFormat.requiredTool(from: sourceFormat, to: targetPreset.targetFormat)
            : targetPreset.requiredTool
        let status = tool.isAvailable ? "available" : "not installed"
        if sourceFormat.isImage && targetPreset.targetFormat == .webp {
            let webpStatus = WebPEncoder.path == nil ? "not installed" : "available"
            return "ImageIO + cwebp • \(webpStatus) • \(sourceFormat.rawValue) → webp"
        }
        return "\(tool.rawValue) • \(status) • \(sourceFormat.rawValue) → \(targetPreset.targetFormat.rawValue)"
    }

    func configureConversionState(for url: URL) {
        let detectedSourceFormat = MediaFormat.from(extension: url.pathExtension.lowercased())
        var targetPresets = detectedSourceFormat.map { MediaConversionPreset.presets(for: $0) } ?? []
        if detectedSourceFormat == .webm { targetPresets.append(.webmVP9) }
        if detectedSourceFormat == .webp { targetPresets.append(.webpImage) }
        availablePresets = targetPresets
        availableFormats = targetPresets.map(\.targetFormat).deduplicated()

        if let stored = storedTargetPreset(), targetPresets.contains(stored) {
            targetPreset = stored
        } else if let stored = storedTargetFormat(),
                  let matchingPreset = MediaConversionPreset.defaultPreset(for: detectedSourceFormat ?? .mp4, target: stored),
                  targetPresets.contains(matchingPreset) {
            targetPreset = matchingPreset
        } else if let first = targetPresets.first {
            targetPreset = first
        }

        outputName = url.deletingPathExtension().lastPathComponent
        if detectedSourceFormat == .webm && targetPreset == .webmVP9 { outputName += "-sticker" }
        if detectedSourceFormat == .webp && targetPreset == .webpImage { outputName += "-sticker" }
        telegramVideoSticker = false
        telegramStaticSticker = false
        clipStartText = ""
        clipDurationText = ""
        let storedDirectory = UserDefaults.standard.string(forKey: PreferenceKeys.customOutputDirectory)
        var isDirectory = ObjCBool(false)
        if let storedDirectory, FileManager.default.fileExists(atPath: storedDirectory, isDirectory: &isDirectory),
           isDirectory.boolValue {
            customOutputDirectory = storedDirectory
        } else {
            customOutputDirectory = nil
        }
        deleteOriginal = UserDefaults.standard.bool(forKey: PreferenceKeys.deleteOriginal)
    }

    // MARK: - Use the current source directory
    func useSourceDirectory() {
        customOutputDirectory = nil
        UserDefaults.standard.removeObject(forKey: PreferenceKeys.customOutputDirectory)
    }

    // MARK: - Choose and remember a custom output directory
    func chooseOutputDir() {
        let activePresentation = presentationID
        Task {
            let openPanel = NSOpenPanel()
            openPanel.canChooseFiles = false
            openPanel.canChooseDirectories = true
            openPanel.allowsMultipleSelection = false
            openPanel.prompt = "Choose"
            openPanel.directoryURL = outputDirectory
            guard await SystemPanelPresenter.response(for: openPanel) == .OK,
                  presentationID == activePresentation, let url = openPanel.url else { return }
            customOutputDirectory = url.path
            UserDefaults.standard.set(url.path, forKey: PreferenceKeys.customOutputDirectory)
        }
    }

    func performConvert() {
        guard !CntMenuCoord.shared.isProcessing, isValidConversion, let currentURL, let destination = outputURL else { return }
        let currentFile = CustomFile(path: currentURL.path)
        let resolvedAppState = appState ?? AppStateProvider.shared
        guard let resolvedAppState else { return }
        let preset = targetPreset
        let panelSide = currentPanelSide
        let shouldDeleteOriginal = deleteOriginal
        let options = MediaConversionOptions(
            imageQuality: imageQuality,
            preserveImageMetadata: preserveImageMetadata,
            gifSizeLimitEnabled: gifSizeLimitEnabled,
            telegramVideoSticker: telegramVideoSticker,
            telegramStaticSticker: telegramStaticSticker,
            clipStartSeconds: Double(clipStartText),
            clipDurationSeconds: Double(clipDurationText)
        )

        hide()
        advanceSelection(after: currentURL, deletingOriginal: shouldDeleteOriginal, on: panelSide, appState: resolvedAppState)
        Task {
            await CntMenuCoord.shared.performMediaConversion(
                file: currentFile,
                targetFormat: preset.targetFormat,
                outputURL: destination,
                appState: resolvedAppState,
                preset: preset,
                options: options,
                deleteOriginal: shouldDeleteOriginal
            )
        }
    }

    func defaultFrame() -> NSRect {
        let size = LayoutConstants.panelSize
        if let main = NSApp.mainWindow {
            let frame = main.frame
            return NSRect(
                x: frame.midX - size.width / 2,
                y: frame.midY - size.height / 2,
                width: size.width,
                height: size.height
            )
        }
        if let screen = NSScreen.main?.visibleFrame {
            return NSRect(
                x: screen.midX - size.width / 2,
                y: screen.midY - size.height / 2,
                width: size.width,
                height: size.height
            )
        }
        return NSRect(origin: .zero, size: size)
    }

    func persistPreferences() {
        UserDefaults.standard.set(targetFormat.rawValue, forKey: PreferenceKeys.targetFormat)
        UserDefaults.standard.set(targetPreset.rawValue, forKey: PreferenceKeys.targetPreset)
        UserDefaults.standard.set(deleteOriginal, forKey: PreferenceKeys.deleteOriginal)
    }

    func storedTargetFormat() -> MediaFormat? {
        guard let rawValue = UserDefaults.standard.string(forKey: PreferenceKeys.targetFormat) else {
            return nil
        }
        return MediaFormat(rawValue: rawValue)
    }

    func storedTargetPreset() -> MediaConversionPreset? {
        guard let rawValue = UserDefaults.standard.string(forKey: PreferenceKeys.targetPreset) else {
            return nil
        }
        return MediaConversionPreset(rawValue: rawValue)
    }

    func isAnimatedImage(at url: URL) -> Bool {
        guard let imageSource = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return false
        }
        return CGImageSourceGetCount(imageSource) > 1
    }
}
