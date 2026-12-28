// ExternalToolDoctor.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 27.05.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Diagnostics and repair flow for external command-line tools.

import AppKit
import ExternalToolsKit
import FileModelKit
import Foundation

// MARK: - ExternalToolHealthKind

enum ExternalToolHealthKind: String, Codable, Sendable {
    case ok
    case missing
    case incomplete
    case broken

    var isUsable: Bool { self == .ok }
}

// MARK: - ExternalToolHealthReport

struct ExternalToolHealthReport: Identifiable, Sendable {
    let tool: ExternalTool
    let kind: ExternalToolHealthKind
    let summary: String
    let details: String
    let checkedAt: Date

    var id: String { tool.id }
    var canRepair: Bool { tool.brewFormula != nil && !tool.isSystemTool }
}

// MARK: - ExternalToolDoctor

@MainActor
@Observable
final class ExternalToolDoctor {
    static let shared = ExternalToolDoctor()

    private(set) var reports: [String: ExternalToolHealthReport] = [:]
    private(set) var isChecking = false
    private(set) var isRepairing = false

    private init() {}

    // MARK: - Public API

    func diagnoseAll() async {
        isChecking = true
        for tool in ExternalToolCatalog.allTools {
            reports[tool.id] = await diagnose(tool)
        }
        isChecking = false
        ExternalToolRegistry.shared.refreshAll(force: true)
    }

    func diagnose(_ tool: ExternalTool) async -> ExternalToolHealthReport {
        guard let path = tool.resolvedPath else {
            return report(tool: tool, kind: .missing, summary: "Not installed", details: tool.installHint)
        }
        if tool.id == ExternalToolCatalog.ffmpeg.id {
            return await diagnoseFFmpeg(tool: tool, path: path)
        }
        if tool.id == ExternalToolCatalog.ffprobe.id || tool.id == ExternalToolCatalog.cwebp.id {
            return await diagnoseVersionedTool(tool: tool, path: path, arguments: ["-version"])
        }
        if tool.id == ExternalToolCatalog.supergif.id || tool.id == ExternalToolCatalog.gifski.id || tool.id == ExternalToolCatalog.lzop.id {
            return await diagnoseVersionedTool(tool: tool, path: path, arguments: ["--version"])
        }
        if tool.id == ExternalToolCatalog.sevenZip.id {
            return await diagnoseSevenZip(tool: tool, path: path)
        }
        return report(tool: tool, kind: .ok, summary: "Available", details: path)
    }

    func ensureReady(toolID: String, context: String) async -> Bool {
        guard let tool = ExternalToolCatalog.allTools.first(where: { $0.id == toolID }) else { return true }
        let current = await diagnose(tool)
        reports[tool.id] = current
        guard !current.kind.isUsable else { return true }
        guard await promptRepair(tool: tool, report: current, context: context) else { return false }
        let repaired = await diagnose(tool)
        reports[tool.id] = repaired
        ExternalToolRegistry.shared.refreshSingle(tool.id)
        return repaired.kind.isUsable
    }

    func ensureReady(conversionTool: ConversionTool, context: String) async -> Bool {
        switch conversionTool {
        case .imageIO:
            return true
        case .ffmpeg, .lottieAndFFmpeg:
            return await ensureReady(toolID: ExternalToolCatalog.ffmpeg.id, context: context)
        case .gifski:
            let ffmpegReady = await ensureReady(toolID: ExternalToolCatalog.ffmpeg.id, context: context)
            guard ffmpegReady else { return false }
            let gifskiReady = await ensureReady(toolID: ExternalToolCatalog.gifski.id, context: context)
            return gifskiReady
        }
    }

    // MARK: - Install or explain manual setup
    func promptRepair(tool: ExternalTool, report: ExternalToolHealthReport, context: String) async -> Bool {
        if tool.brewFormula == nil, let website = tool.websiteURL, let url = URL(string: website) {
            let action = await ErrorAlertService.choose(title: "Install \(tool.name)",
                message: "\(context)\n\nDownload the macOS command-line tools and place \(tool.id) in ~/.local/bin. Then retry.",
                buttons: ["Open Download Page", "Cancel"])
            if action == 0 { NSWorkspace.shared.open(url) }
            return false
        }
        let issue = ExternalToolCatalog.brew.resolvedPath.map { HomebrewAccess.issue(for: $0) ?? "" }
            ?? "Homebrew is missing. See https://brew.sh for setup instructions before using this command."
        let canRepair = issue.isEmpty && report.canRepair
        let buttons = canRepair
            ? [report.kind == .missing ? "Install Now" : "Repair Now", "Copy Command", "Cancel"]
            : ["Copy Command", "Homebrew Instructions", "Cancel"]
        let choice = await ErrorAlertService.choose(
            title: report.kind == .missing ? "Install \(tool.name)" : "Repair \(tool.name)",
            message: """
                \(context)

                Status: \(report.summary)

                \(issue.isEmpty ? "Run with Homebrew?" : issue)
                \(repairCommand(for: tool, report: report))
                """,
            buttons: buttons,
            style: .warning
        )
        if choice == (canRepair ? 1 : 0) {
            copyCommand(repairCommand(for: tool, report: report))
            return false
        }
        if !canRepair, choice == 1, let url = URL(string: "https://brew.sh/") {
            NSWorkspace.shared.open(url)
        }
        guard canRepair, choice == 0 else { return false }
        return await repair(tool, reinstall: report.kind != .missing)
    }

    // MARK: - Repair each Homebrew formula once
    func repairMissingAndBrokenTools() async {
        guard let path = ExternalToolCatalog.brew.resolvedPath else { return }
        if let issue = HomebrewAccess.issue(for: path) {
            _ = await ErrorAlertService.choose(title: "Homebrew access required", message: issue, buttons: ["OK"], style: .warning)
            return
        }
        isRepairing = true
        defer { isRepairing = false }
        var attempted = Set<String>()
        for tool in ExternalToolCatalog.optionalTools {
            let current = await diagnose(tool)
            reports[tool.id] = current
            if let formula = tool.brewFormula, !current.kind.isUsable, attempted.insert(formula).inserted {
                _ = await repair(tool, reinstall: current.kind != .missing)
                reports[tool.id] = await diagnose(tool)
            }
        }
        ExternalToolRegistry.shared.refreshAll(force: true)
    }

    // MARK: - Diagnostics

    private func diagnoseFFmpeg(tool: ExternalTool, path: String) async -> ExternalToolHealthReport {
        let encoders = await run(path, arguments: ["-hide_banner", "-encoders"])
        guard encoders.exitCode == 0 else {
            return report(tool: tool, kind: .broken, summary: "ffmpeg failed", details: encoders.combinedOutput)
        }
        let required = ["h264_videotoolbox", "hevc_videotoolbox", "prores_ks", "libvpx-vp9", "libmp3lame", "libopus"]
        let missing = required.filter { !encoders.combinedOutput.contains($0) }
        if !missing.isEmpty {
            return report(tool: tool, kind: .incomplete, summary: "Missing codecs: \(missing.joined(separator: ", "))", details: encoders.combinedOutput)
        }
        return report(tool: tool, kind: .ok, summary: "Media presets ready", details: path)
    }

    private func diagnoseSevenZip(tool: ExternalTool, path: String) async -> ExternalToolHealthReport {
        let result = await run(path, arguments: ["i"])
        guard result.exitCode == 0 else {
            return report(tool: tool, kind: .broken, summary: "7-Zip failed", details: result.combinedOutput)
        }
        let hasFormats = result.combinedOutput.contains("7z") && result.combinedOutput.contains("rar")
        guard hasFormats else {
            return report(tool: tool, kind: .incomplete, summary: "Archive formats list looks incomplete", details: result.combinedOutput)
        }
        return report(tool: tool, kind: .ok, summary: "Archive formats ready", details: path)
    }

    private func diagnoseVersionedTool(tool: ExternalTool, path: String, arguments: [String]) async -> ExternalToolHealthReport {
        let result = await run(path, arguments: arguments)
        guard result.exitCode == 0 else {
            return report(tool: tool, kind: .broken, summary: "\(tool.name) failed", details: result.combinedOutput)
        }
        return report(tool: tool, kind: .ok, summary: "Available", details: result.combinedOutput.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func report(tool: ExternalTool, kind: ExternalToolHealthKind, summary: String, details: String) -> ExternalToolHealthReport {
        ExternalToolHealthReport(tool: tool, kind: kind, summary: summary, details: details, checkedAt: Date())
    }

    // MARK: - Repair

    // MARK: - Install a missing item from the setup sheet
    func installMissing(_ tool: ExternalTool, cask: Bool = false) async -> String? {
        guard !isRepairing, !isChecking else { return "Another tool operation is running." }
        return await performInstallation(tool, reinstall: false, cask: cask)
    }

    // MARK: - Offer actionable instructions in the window that requested repair
    private func repair(_ tool: ExternalTool, reinstall: Bool) async -> Bool {
        if let failure = await performInstallation(tool, reinstall: reinstall) {
            let verb = reinstall ? "reinstall" : "install"
            let command = tool.brewFormula.map { "brew \(verb) \($0)" } ?? tool.installHint
            let action = await ErrorAlertService.choose(title: "\(tool.name) installation failed",
                message: "\(failure)\n\nRun this command in Terminal and retry:\n\(command)",
                buttons: ["Copy Command", "Close"], style: .warning)
            if action == 0 { copyCommand(command) }
            return false
        }
        InAppNoticeCenter.shared.showToast("\(tool.name) is ready", scope: .settings, systemImage: "checkmark.circle.fill", tint: .green)
        return true
    }

    // MARK: - Verify the actual executable after Homebrew exits
    private func performInstallation(_ tool: ExternalTool, reinstall: Bool, cask: Bool = false) async -> String? {
        guard let brewPath = ExternalToolCatalog.brew.resolvedPath, let formula = tool.brewFormula else {
            return "Install Homebrew from https://brew.sh first."
        }
        if let issue = HomebrewAccess.issue(for: brewPath) { return issue }
        let wasRepairing = isRepairing
        isRepairing = true
        defer { isRepairing = wasRepairing }
        let verb = reinstall ? "reinstall" : "install"
        log.info("[ExternalTools] \(verb) \(formula)")
        let result = await run(brewPath, arguments: cask ? [verb, "--cask", formula] : [verb, formula], installing: true)
        ExternalToolRegistry.shared.refreshAll(force: true)
        for component in ExternalToolCatalog.optionalTools where component.brewFormula == formula {
            reports[component.id] = await diagnose(component)
        }
        guard result.exitCode == 0 else {
            return "Homebrew exit \(result.exitCode)\n" + String(result.combinedOutput.suffix(500))
        }
        if cask, !tool.isInstalled { return "\(tool.name) executable was not found after installation." }
        if let issue = reports.values.first(where: { $0.tool.brewFormula == formula && !$0.kind.isUsable }) {
            return "\(issue.tool.name): \(issue.summary)"
        }
        return nil
    }

    private func repairCommand(for tool: ExternalTool, report: ExternalToolHealthReport) -> String {
        guard let formula = tool.brewFormula else { return tool.installHint }
        let verb = report.kind == .missing ? "install" : "reinstall"
        return "brew \(verb) \(formula)"
    }

    private func copyCommand(_ command: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
        log.info("[ExternalTools] copied '\(command)' to clipboard")
    }

    // MARK: - Process

    private nonisolated func run(_ executablePath: String, arguments: [String], installing: Bool = false) async -> ToolProcessResult {
        await Task.detached(priority: .utility) {
            let process = Process()
            let output = Pipe()
            process.executableURL = URL(fileURLWithPath: executablePath)
            process.arguments = arguments
            process.standardInput = FileHandle.nullDevice
            if URL(fileURLWithPath: executablePath).lastPathComponent == "supergif" {
                var environment = ProcessInfo.processInfo.environment
                environment["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
                process.environment = environment
            }
            if installing {
                var environment = ProcessInfo.processInfo.environment
                environment["HOMEBREW_NO_AUTO_UPDATE"] = "1"
                environment["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
                process.environment = environment
                process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
            }
            process.standardOutput = output
            process.standardError = output
            do {
                try process.run()
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                let text = String(data: data, encoding: .utf8) ?? ""
                return ToolProcessResult(exitCode: process.terminationStatus, combinedOutput: text)
            } catch {
                return ToolProcessResult(exitCode: -1, combinedOutput: error.localizedDescription)
            }
        }.value
    }
}

// MARK: - ToolProcessResult

private struct ToolProcessResult: Sendable {
    let exitCode: Int32
    let combinedOutput: String
}
