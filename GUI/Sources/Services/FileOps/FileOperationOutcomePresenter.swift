// FileOperationOutcomePresenter.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Consistent completion, cancellation, and failure feedback for file operations.

import AppKit
import Foundation

// MARK: - File Operation Outcome Presenter
@MainActor
enum FileOperationOutcomePresenter {
    static let toastDisplayDuration: Duration = .milliseconds(1_600)
    static let bannerDisplayDuration: Duration = .milliseconds(5_333)

    enum Operation {
        case copy
        case move
        case delete
        case remoteDelete
        case rename
        case pack
        case photoMetadata
        case shareLink
        var completedVerb: String {
            switch self {
            case .copy: return "Copied"
            case .move: return "Moved"
            case .delete: return "Moved to Trash"
            case .remoteDelete: return "Deleted"
            case .rename: return "Renamed"
            case .pack: return "Created"
            case .shareLink: return "Share+Link ready"
            case .photoMetadata: return "Updated photo metadata for"
            }
        }
        var failureTitle: String {
            switch self {
            case .copy: return "Copy Failed"
            case .move: return "Move Failed"
            case .delete: return "Move to Trash Failed"
            case .remoteDelete: return "Remote Delete Failed"
            case .rename: return "Rename Failed"
            case .pack: return "Archive Creation Failed"
            case .shareLink: return "Share+Link Failed"
            case .photoMetadata: return "Photo Metadata Update Failed"
            }
        }
        var actionTitle: String {
            switch self {
            case .copy: return "Copy"
            case .move: return "Move"
            case .delete: return "Move to Trash"
            case .remoteDelete: return "Delete"
            case .rename: return "Rename"
            case .pack: return "Archive creation"
            case .shareLink: return "Share+Link"
            case .photoMetadata: return "Apply Photo Metadata"
            }
        }
        var icon: String {
            switch self {
            case .copy: return "doc.on.doc.fill"
            case .move: return "folder.fill"
            case .delete, .remoteDelete: return "trash.fill"
            case .rename: return "pencil.line"
            case .pack: return "archivebox.fill"
            case .shareLink: return "link.badge.plus"
            case .photoMetadata: return "photo"
            }
        }
    }

    // MARK: - Success
    static func success(
        _ operation: Operation,
        itemCount: Int = 1,
        resultURL: URL? = nil,
        displayName: String? = nil,
        sourceURLs: [URL] = [],
        detailMessage: String? = nil,
        undo: UndoOperation? = nil,
        historyOnly: Bool = false
    ) {
        let object = displayName ?? countDescription(itemCount)
        let details = detailMessage ?? operationDetails(operation: operation, sourceURLs: sourceURLs, resultURL: resultURL)
        ProgressPanel.recordBackgroundResult(success: true, title: "\(operation.completedVerb) \(object)", details: details)
        InAppNoticeCenter.shared.showToast(
            "\(operation.completedVerb) \(object)",
            message: details,
            systemImage: operation.icon,
            tint: .green,
            displayDuration: toastDisplayDuration,
            suppressTransientPresentation: historyOnly || ProgressPanel.background != nil || ProgressPanel.shared.isVisible,
            actionTitle: undo == nil ? (resultURL == nil ? nil : "Open Result") : "Undo",
            isActionAvailable: undo?.isAvailable,
            action: undo?.action ?? openAction(for: resultURL)
        )
    }

    // MARK: - Undo Operation
    struct UndoOperation {
        let isAvailable: () -> Bool
        let action: () -> Void
    }

    static func moveUndo(from currentURLs: [URL], to originalURLs: [URL], refresh: @escaping () -> Void) -> UndoOperation? {
        guard currentURLs.count == originalURLs.count, !currentURLs.isEmpty else { return nil }
        let trashed = currentURLs.first?.pathComponents.contains(where: { $0 == ".Trash" || $0 == ".Trashes" }) == true
        let renamed = currentURLs.first?.deletingLastPathComponent() == originalURLs.first?.deletingLastPathComponent()
        let name = trashed ? "Move to Trash" : renamed ? "Rename" : "Move"
        if !trashed { FileShelf.shared.relocate(Array(zip(originalURLs, currentURLs))) }
        let steps = zip(currentURLs, originalURLs).map { OperationHistory.Step($0, $1) }
        return OperationHistory.shared.register(name, steps, followsShelf: !trashed, refresh: refresh)
    }

    // MARK: - Undo Copy
    static func copyUndo(progress: FileOpProgress, sources: [URL], refresh: @escaping () -> Void) -> UndoOperation? {
        guard !progress.replacedCopyDestination,
              sources.allSatisfy({ (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }) else { return nil }
        return copyUndo(copiedURLs: progress.completedTransfers.map(\.destination), refresh: refresh)
    }

    // MARK: - Undo Copied URLs
    static func copyUndo(copiedURLs: [URL], refresh: @escaping () -> Void) -> UndoOperation? {
        OperationHistory.shared.register("Copy", copiedURLs.map { OperationHistory.Step($0, nil) }, followsShelf: false, refresh: refresh)
    }

    // MARK: - Failure
    static func failure(_ operation: Operation, error: Error, retry: (() -> Void)? = nil, undo: UndoOperation? = nil) {
        guard !(error is ProgressOperationError) else { return }
        failure(operation, message: error.localizedDescription, retry: retry, undo: undo)
    }

    static func failure(_ operation: Operation, message: String, retry: (() -> Void)? = nil, undo: UndoOperation? = nil) {
        ProgressPanel.recordBackgroundResult(success: false, title: operation.failureTitle, details: message)
        let fallbackReport = {
            FeedbackReporter.reviewError(title: operation.failureTitle, message: message)
        }
        InAppNoticeCenter.shared.showBanner(
            title: operation.failureTitle,
            message: message,
            systemImage: "xmark.octagon.fill",
            tint: .red,
            displayDuration: bannerDisplayDuration,
            suppressTransientPresentation: ProgressPanel.background != nil || ProgressPanel.shared.isVisible,
            actionTitle: retry == nil ? (undo == nil ? "Report" : "Undo") : "Retry",
            isActionAvailable: retry == nil ? undo?.isAvailable : nil,
            action: retry ?? undo?.action ?? fallbackReport
        )
    }

    // MARK: - Cancelled
    static func cancelled(_ operation: Operation, message: String? = nil) {
        ProgressPanel.recordBackgroundResult(success: false, title: "\(operation.actionTitle) cancelled", details: message)
        InAppNoticeCenter.shared.showToast(
            "\(operation.actionTitle) cancelled",
            message: message,
            systemImage: "stop.circle.fill",
            tint: .secondary,
            displayDuration: toastDisplayDuration,
            suppressTransientPresentation: ProgressPanel.background != nil || ProgressPanel.shared.isVisible
        )
    }

    private static func countDescription(_ count: Int) -> String {
        count == 1 ? "1 item" : "\(count) items"
    }

    private static func operationDetails(operation: Operation, sourceURLs: [URL], resultURL: URL?) -> String? {
        var details: [String] = []
        let sourceLabel: String
        switch operation {
            case .delete, .remoteDelete: sourceLabel = "Removed"
            default: sourceLabel = "From"
        }
        for sourceURL in sourceURLs {
            details.append("\(sourceLabel): \(sourceURL.isFileURL ? sourceURL.path : sourceURL.absoluteString)")
        }
        if let resultURL {
            details.append("To: \(resultURL.isFileURL ? resultURL.path : resultURL.absoluteString)")
        }
        return details.isEmpty ? nil : details.joined(separator: "\n")
    }

    private static func openAction(for url: URL?) -> (() -> Void)? {
        guard let url else { return nil }
        return {
            if url.isFileURL {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } else {
                NSWorkspace.shared.open(url)
            }
        }
    }
}
