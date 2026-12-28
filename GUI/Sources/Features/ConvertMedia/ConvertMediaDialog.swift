// ConvertMediaDialog.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 12.04.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Convert Media dialog — glass-panel style matching Network Neighborhood.

import AppKit
import ExternalToolsKit
import FileModelKit
import SwiftUI

struct ConvertMediaDialog: View {
    let file: CustomFile
    let onConvert: (MediaConversionPreset, URL) -> Void
    let onCancel: () -> Void
    var onNavigate: ((URL) -> Void)?
    var onDismiss: (() -> Void)?

    @State var showSupergifSetup = false
    @State private var missingSupergifTools = Self.supergifTools.filter { !$0.isInstalled }
    @State var targetFormat: MediaFormat
    @State var targetPreset: MediaConversionPreset
    @State var outputName: String
    @State var outputDir: String
    @State var availableFormats: [MediaFormat]
    @State var availablePresets: [MediaConversionPreset]
    @FocusState var isNameFieldFocused: Bool
    @State var configuredWindowNumber: Int?
    @State var windowObserverTokens: [NSObjectProtocol] = []

    let sourceFormat: MediaFormat?

    private static let supergifTools = [ExternalToolCatalog.supergif, ExternalToolCatalog.ffmpeg, ExternalToolCatalog.ffprobe]

    var canSetUpSupergif: Bool {
        sourceFormat?.isVideo == true && targetPreset.supergifRate != nil && !missingSupergifTools.isEmpty
    }

    enum Layout {
        static let minWidth: CGFloat = 400
        static let idealWidth: CGFloat = 460
        static let minHeight: CGFloat = 300
        static let outerCornerRadius: CGFloat = 14
        static let sectionCornerRadius: CGFloat = 12
        static let hPad: CGFloat = 12
        static let compactHPad: CGFloat = 10
        static let sectionHeaderHorizontalPadding: CGFloat = 12
        static let sectionHeaderTopPadding: CGFloat = 10
        static let sectionHeaderBottomPadding: CGFloat = 4
        static let panelTintOpacity: Double = 0.10
        static let headerTintOpacity: Double = 0.12
        static let sectionTintOpacity: Double = 0.08
        static let borderOpacity: Double = 0.20
        static let chipCornerRadius: CGFloat = 6
        static let borderLineWidth: CGFloat = 0.8
    }

    enum WindowState {
        static let becomeMainNotification = NSWindow.didBecomeMainNotification
    }

    init(file: CustomFile, onConvert: @escaping (MediaConversionPreset, URL) -> Void, onCancel: @escaping () -> Void) {
        self.file = file
        self.onConvert = onConvert
        self.onCancel = onCancel

        let fileExtension = file.urlValue.pathExtension.lowercased()
        let detectedSourceFormat = MediaFormat.from(extension: fileExtension)
        let targetPresets = detectedSourceFormat.map { MediaConversionPreset.presets(for: $0) } ?? []
        let targetFormats = targetPresets.map(\.targetFormat).deduplicated()
        let selectedPreset = targetPresets.first ?? .mp4H264VideoToolbox
        let baseName = (file.nameStr as NSString).deletingPathExtension
        let outputDirectory = file.urlValue.deletingLastPathComponent().path

        sourceFormat = detectedSourceFormat
        _availableFormats = State(initialValue: targetFormats)
        _availablePresets = State(initialValue: targetPresets)
        _targetPreset = State(initialValue: selectedPreset)
        _targetFormat = State(initialValue: selectedPreset.targetFormat)
        _outputName = State(initialValue: baseName)
        _outputDir = State(initialValue: outputDirectory)
    }

    var outputURL: URL {
        URL(fileURLWithPath: outputDir)
            .appendingPathComponent(outputName)
            .appendingPathExtension(targetPreset.targetFormat.fileExtension)
    }

    var isValid: Bool {
        let name = outputName.trimmingCharacters(in: .whitespacesAndNewlines)
        return !name.isEmpty && name != "." && name != ".." && !name.contains("/") && !availablePresets.isEmpty && sourceFormat != nil
    }

    var toolInfo: String {
        if let status = targetPreset.supergifStatus { return status }
        guard let sourceFormat else { return "" }
        if sourceFormat.isImage && targetPreset.targetFormat == .webp {
            return WebPEncoder.path == nil ? "ImageIO + cwebp ❌ not installed" : "ImageIO + cwebp ✅"
        }
        let tool = sourceFormat == .tgs || sourceFormat == .json
            ? MediaFormat.requiredTool(from: sourceFormat, to: targetPreset.targetFormat)
            : targetPreset.requiredTool
        if tool == .gifski {
            let gifskiOK = FileManager.default.isExecutableFile(atPath: ConversionTool.gifskiPath)
            let ffmpegOK = FileManager.default.isExecutableFile(atPath: ConversionTool.ffmpegPath)
            if gifskiOK && ffmpegOK {
                return "gifski + ffmpeg ✅"
            }
            if ffmpegOK {
                return "gifski ❌ (fallback: ffmpeg)"
            }
            return "gifski ❌  ffmpeg ❌"
        }
        let status = tool.isAvailable ? "✅" : "❌ not installed"
        return "\(tool.rawValue) \(status) • \(sourceFormat.rawValue) → \(targetPreset.targetFormat.rawValue)"
    }

    var body: some View {
        VStack(spacing: 10) {
            headerBar
            sourceCard
            targetCard
            outputCard
            toolStatusBar
            buttonBar
        }
        .frame(minWidth: Layout.minWidth, idealWidth: Layout.idealWidth, minHeight: Layout.minHeight)
        .keyboardFocusSection()
        .padding(.top, 10)
        .dialogWindowSurface(cornerRadius: Layout.outerCornerRadius)
        .overlay(panelBorder)
        .clipShape(RoundedRectangle(cornerRadius: Layout.outerCornerRadius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Layout.outerCornerRadius, style: .continuous))
        .higAutoFocusTextField()
        .background(windowConfigurator)
        .sheet(isPresented: $showSupergifSetup, onDismiss: refreshSupergifTools) {
            ExternalToolSetup(tools: Self.supergifTools, purpose: "Install Supergif and the FFmpeg tools it uses to convert short videos to GIF.")
        }
        .onAppear {
            refreshSupergifTools()
            isNameFieldFocused = true
        }
        .onDisappear {
            cleanupWindowState()
        }
        .onKeyPress(.escape) {
            onCancel()
            return .handled
        }
    }

    // MARK: - Refresh optional GIF tools
    private func refreshSupergifTools() {
        missingSupergifTools = Self.supergifTools.filter { !$0.isInstalled }
    }
}
