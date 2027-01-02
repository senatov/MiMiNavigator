// CompressService.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 04.02.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Service for macOS native Compress functionality (like Finder's "Compress")

import Foundation

// MARK: - Compress Service
/// Handles macOS native compression (creates .zip archives like Finder)
final class CompressService: @unchecked Sendable {

    static let shared = CompressService()

    private init() {
        log.debug("\(#function) CompressService initialized")
    }

    // MARK: - Compress Files

    /// Compresses files — uses `zip` for password protection, `ditto` otherwise
    @discardableResult
    func compress(
        files: [URL],
        archiveName: String,
        destination: URL,
        moveToArchive: Bool = false,
        compressionLevel: CompressionLevel = .normal,
        password: String? = nil,
        onStage: (@Sendable (String) -> Void)? = nil,
        onLog: (@Sendable (String) -> Void)? = nil,
        onProgress: (@Sendable (Double?) -> Void)? = nil,
        processHandle: ActiveArchiveProcess? = nil
    ) async throws -> URL {
        await MainActor.run { MemoryDiagnostics.shared.checkpoint("compress.before") }
        defer { Task { @MainActor in MemoryDiagnostics.shared.checkpoint("compress.after") } }
        log.debug("\(#function) files.count=\(files.count) level=\(compressionLevel) hasPassword=\(password != nil)")
        guard !files.isEmpty else {
            log.error("\(#function) FAILED: no files to compress")
            throw CompressError.noFilesToCompress
        }

        var archiveURL = destination.appendingPathComponent(archiveName)
        log.info("\(#function) compressing \(files.count) item(s) → '\(archiveURL.path)' level=\(compressionLevel.rawValue)")
        onStage?("Preparing compression…")
        onProgress?(0.05)
        onLog?("Archive: \(archiveName)")
        onLog?("Destination: \(destination.path)")
        onLog?("Items: \(files.count)")
        onLog?("Level: \(compressionLevel.displayName)")
        onLog?("Encrypted: \((password?.isEmpty == false) ? "yes" : "no")")

        let verification = await UserPreferences.shared.archiveVerification(for: .zip)
        if files.count == 1 && (password ?? "").isEmpty {
            let staged = try StagedArchive(destination: archiveURL, sources: files)
            defer { staged.cleanup() }
            try await compressWithDitto(
                source: files[0], to: staged.url, compressionLevel: compressionLevel,
                onStage: onStage, onLog: onLog, onProgress: onProgress, processHandle: processHandle
            )
            onStage?("Verifying archive…")
            onProgress?(0.95)
            try await staged.commit(format: .zip, verification: verification, password: nil, handle: processHandle)
        } else {
            onStage?("Compressing with zip…")
            onProgress?(nil)
            let base = archiveName.hasSuffix(".zip") ? String(archiveName.dropLast(4)) : archiveName
            let result = try await ArchiveService.shared.createArchive(
                from: files, to: destination, archiveName: base, format: .zip,
                compressionLevel: compressionLevel, password: password, verification: verification,
                onProgress: onLog, processHandle: processHandle
            )
            archiveURL = result
        }
        // Move originals to trash if requested
        if moveToArchive {
            onStage?("Removing source files…")
            for file in files {
                try Task.checkCancellation()
                try processHandle?.checkCancellation()
                do {
                    _ = try await FileRecycleService.recycle(file)
                    log.debug("\(#function) removed original: '\(file.path)'")
                    onLog?("Removed source: \(file.lastPathComponent)")
                } catch {
                    log.error("\(#function) FAILED to remove original: '\(file.path)' error='\(error.localizedDescription)'")
                    throw CompressError.moveToArchiveFailed(file.lastPathComponent, error.localizedDescription)
                }
            }
        }
        
        return archiveURL
    }

    // MARK: - Ditto Compression (no password)

    private func compressWithDitto(
        source: URL,
        to archiveURL: URL,
        compressionLevel: CompressionLevel,
        onStage: (@Sendable (String) -> Void)?,
        onLog: (@Sendable (String) -> Void)?,
        onProgress: (@Sendable (Double?) -> Void)?,
        processHandle: ActiveArchiveProcess?
    ) async throws {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")

        var args = ["-c", "-k"]

        // Compression level: ditto uses --zlibCompressionLevel (1-9)
        if compressionLevel != .normal {
            args.append("--zlibCompressionLevel")
            args.append("\(compressionLevel.rawValue)")
        }

        var directory = ObjCBool(false)
        if FileManager.default.fileExists(atPath: source.path, isDirectory: &directory), directory.boolValue {
            args.append("--keepParent")
        }
        args += [source.path, archiveURL.path]
        task.arguments = args
        log.debug("\(#function) ditto \(args.joined(separator: " "))")
        onStage?("Compressing with ditto…")
        onProgress?(nil)
        onLog?("Tool: ditto")
        onLog?("Command: ditto \(args.joined(separator: " "))")

        let pipe = Pipe()
        task.standardError = pipe
        let outputPipe = Pipe()
        task.standardOutput = outputPipe
        do {
            try await ArchiveProcessRunner.runWithProgress(
                task,
                errorPipe: pipe,
                outputPipe: outputPipe,
                onLine: { line in onLog?(line) },
                processHandle: processHandle
            )
        } catch {
            log.error("\(#function) ditto FAILED error='\(error.localizedDescription)'")
            throw CompressError.compressionFailed(error.localizedDescription)
        }
    }
}

// MARK: - Compress Errors

enum CompressError: LocalizedError {
    case noFilesToCompress
    case compressionFailed(String)
    case moveToArchiveFailed(String, String)

    var errorDescription: String? {
        switch self {
        case .noFilesToCompress:
            return "No files selected for compression"
        case .compressionFailed(let message):
            return "Compression failed: \(message)"
        case .moveToArchiveFailed(let fileName, let message):
            return "Archive created, but failed to remove '\(fileName)': \(message)"
        }
    }
}
