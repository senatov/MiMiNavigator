// InAppNoticeCenter.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Queued in-app toast and error banner presentation for app windows.

import SwiftUI

// MARK: - In-App Notice
struct InAppNotice: Identifiable {
    enum Kind: Equatable {
        case toast
        case banner
    }

    enum Scope: Hashable {
        case main
        case connectToServer
        case findFiles
        case multiRename
        case networkNeighborhood
        case settings
        case mediaConvert
    }

    let id: UUID
    let createdAt: Date
    let kind: Kind
    let scope: Scope
    let title: String
    let message: String?
    let systemImage: String
    let tint: Color
    let displayDuration: Duration?
    let actionTitle: String?
    let isActionAvailable: (() -> Bool)?
    let action: (() -> Void)?

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        kind: Kind,
        scope: Scope,
        title: String,
        message: String?,
        systemImage: String,
        tint: Color,
        displayDuration: Duration? = nil,
        actionTitle: String?,
        isActionAvailable: (() -> Bool)? = nil,
        action: (() -> Void)?
    ) {
        self.id = id
        self.createdAt = createdAt
        self.kind = kind
        self.scope = scope
        self.title = title
        self.message = message
        self.systemImage = systemImage
        self.tint = tint
        self.displayDuration = displayDuration
        self.actionTitle = actionTitle
        self.isActionAvailable = isActionAvailable
        self.action = action
    }
}

// MARK: - In-App Notice Center
@MainActor
@Observable
final class InAppNoticeCenter {
    private struct PersistedNotice: Codable {
        let id: UUID
        let createdAt: Date
        let isBanner: Bool
        let title: String
        let message: String?
        let systemImage: String
        let actionTitle: String?
    }

    static let shared = InAppNoticeCenter()

    private(set) var visibleNotices: [InAppNotice.Scope: InAppNotice] = [:]
    private(set) var history: [InAppNotice] = []
    private(set) var isHistoryVisible = false
    private(set) var automaticDismissalNoticeID: UUID?
    private(set) var historyRivetPulse = 0
    private(set) var historyRivetTint: Color = .green
    private var queuedNotices: [InAppNotice.Scope: [InAppNotice]] = [:]
    private var dismissalTasks: [InAppNotice.Scope: Task<Void, Never>] = [:]
    private var performedActionIDs: Set<UUID> = []
    private let historyLimit = 32
    private let historyDefaultsKey = "inAppNotice.history.v1"

    private init() {
        restoreHistory()
    }

    // MARK: - Present Toast
    func showToast(
        _ title: String,
        message: String? = nil,
        scope: InAppNotice.Scope = .main,
        systemImage: String = "checkmark.circle.fill",
        tint: Color = .green,
        displayDuration: Duration? = nil,
        suppressTransientPresentation: Bool = false,
        actionTitle: String? = nil,
        isActionAvailable: (() -> Bool)? = nil,
        action: (() -> Void)? = nil
    ) {
        present(InAppNotice(kind: .toast, scope: scope, title: title, message: message, systemImage: systemImage, tint: tint, displayDuration: displayDuration, actionTitle: actionTitle, isActionAvailable: isActionAvailable, action: action), suppressTransientPresentation: suppressTransientPresentation)
    }

    // MARK: - Present Banner
    func showBanner(
        title: String,
        message: String,
        scope: InAppNotice.Scope = .main,
        systemImage: String = "exclamationmark.triangle.fill",
        tint: Color = .orange,
        displayDuration: Duration? = nil,
        suppressTransientPresentation: Bool = false,
        actionTitle: String? = nil,
        isActionAvailable: (() -> Bool)? = nil,
        action: (() -> Void)? = nil
    ) {
        present(InAppNotice(kind: .banner, scope: scope, title: title, message: message, systemImage: systemImage, tint: tint, displayDuration: displayDuration, actionTitle: actionTitle, isActionAvailable: isActionAvailable, action: action), suppressTransientPresentation: suppressTransientPresentation)
    }

    // MARK: - Present Error
    func showError(
        title: String,
        message: String,
        scope: InAppNotice.Scope = .main,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        let reportAction = action ?? { FeedbackReporter.reviewError(title: title, message: message) }
        showBanner(
            title: title,
            message: message,
            scope: scope,
            systemImage: "xmark.circle.fill",
            tint: .red,
            actionTitle: actionTitle ?? "Report",
            action: reportAction
        )
    }

    // MARK: - Current Notice
    func notice(for scope: InAppNotice.Scope) -> InAppNotice? {
        visibleNotices[scope]
    }

    // MARK: - Dismiss
    func dismiss(scope: InAppNotice.Scope) {
        dismissalTasks[scope]?.cancel()
        dismissalTasks[scope] = nil
        if automaticDismissalNoticeID == visibleNotices[scope]?.id {
            automaticDismissalNoticeID = nil
        }
        visibleNotices[scope] = nil
        showNextIfNeeded(scope: scope)
    }

    // MARK: - Clear Scope
    func clear(scope: InAppNotice.Scope) {
        dismissalTasks[scope]?.cancel()
        dismissalTasks[scope] = nil
        visibleNotices[scope] = nil
        queuedNotices[scope] = nil
    }

    // MARK: - Perform Action
    func performAction(for notice: InAppNotice) {
        guard isActionAvailable(for: notice) else { return }
        markActionPerformed(notice)
        dismiss(scope: notice.scope)
        notice.action?()
    }

    // MARK: - Perform History Action
    func performHistoryAction(for notice: InAppNotice) {
        guard isActionAvailable(for: notice) else { return }
        markActionPerformed(notice)
        notice.action?()
    }

    /// Remember performed actions to hide their buttons — capped so the set cannot grow forever.
    private func markActionPerformed(_ notice: InAppNotice) {
        guard notice.actionTitle != "Report" else { return }
        if performedActionIDs.count >= 512 { performedActionIDs.removeAll() }
        performedActionIDs.insert(notice.id)
    }

    func isActionAvailable(for notice: InAppNotice) -> Bool {
        (notice.actionTitle == "Report" || !performedActionIDs.contains(notice.id))
            && (notice.isActionAvailable?() ?? (notice.action != nil))
    }

    // MARK: - History
    func toggleHistory() {
        isHistoryVisible.toggle()
    }

    func hideHistory() {
        isHistoryVisible = false
    }

    // MARK: - Queue Management
    private func present(_ notice: InAppNotice, suppressTransientPresentation: Bool = false) {
        history.insert(notice, at: 0)
        if history.count > historyLimit {
            history.removeLast(history.count - historyLimit)
        }
        persistHistory()
        if suppressTransientPresentation {
            if notice.scope == .main {
                historyRivetTint = notice.tint
                historyRivetPulse += 1
            }
            return
        }
        if visibleNotices[notice.scope] == nil {
            display(notice)
            return
        }
        queuedNotices[notice.scope, default: []].append(notice)
    }

    private func display(_ notice: InAppNotice) {
        visibleNotices[notice.scope] = notice
        let displayDuration = notice.displayDuration ?? (notice.kind == .toast ? .seconds(2.4) : .seconds(8))
        dismissalTasks[notice.scope] = Task { @MainActor [weak self] in
            try? await Task.sleep(for: displayDuration)
            guard !Task.isCancelled else { return }
            await self?.automaticallyDismiss(notice)
        }
    }

    private func automaticallyDismiss(_ notice: InAppNotice) async {
        guard visibleNotices[notice.scope]?.id == notice.id else { return }
        automaticDismissalNoticeID = notice.id
        if notice.scope == .main {
            historyRivetTint = notice.tint
            historyRivetPulse += 1
        }
        try? await Task.sleep(for: .milliseconds(440))
        guard !Task.isCancelled, visibleNotices[notice.scope]?.id == notice.id else { return }
        dismissalTasks[notice.scope] = nil
        automaticDismissalNoticeID = nil
        visibleNotices[notice.scope] = nil
        showNextIfNeeded(scope: notice.scope)
    }

    private func showNextIfNeeded(scope: InAppNotice.Scope) {
        guard var queue = queuedNotices[scope], !queue.isEmpty else { return }
        let next = queue.removeFirst()
        queuedNotices[scope] = queue
        display(next)
    }

    // MARK: - History Persistence
    private func persistHistory() {
        let persisted = history.map {
            PersistedNotice(
                id: $0.id,
                createdAt: $0.createdAt,
                isBanner: $0.kind == .banner,
                title: $0.title,
                message: $0.message,
                systemImage: $0.systemImage,
                actionTitle: $0.actionTitle == "Report" ? "Report" : nil
            )
        }
        guard let data = try? JSONEncoder().encode(persisted) else { return }
        UserDefaults.standard.set(data, forKey: historyDefaultsKey)
    }

    private func restoreHistory() {
        guard let data = UserDefaults.standard.data(forKey: historyDefaultsKey),
              let persisted = try? JSONDecoder().decode([PersistedNotice].self, from: data)
        else { return }
        history = persisted.prefix(historyLimit).map { notice in
            let reportAction: (() -> Void)? = notice.actionTitle == "Report"
                ? { FeedbackReporter.reviewError(title: notice.title, message: notice.message ?? "") }
                : nil
            return InAppNotice(
                id: notice.id,
                createdAt: notice.createdAt,
                kind: notice.isBanner ? .banner : .toast,
                scope: .main,
                title: notice.title,
                message: notice.message,
                systemImage: notice.systemImage,
                tint: restoredTint(for: notice.systemImage),
                actionTitle: notice.actionTitle,
                isActionAvailable: nil,
                action: reportAction
            )
        }
        log.info("[NoticeHistory] restored \(history.count) message(s)")
    }

    private func restoredTint(for systemImage: String) -> Color {
        if systemImage.contains("xmark") || systemImage.contains("octagon") { return .red }
        if systemImage.contains("exclamationmark") { return .orange }
        if systemImage.contains("stop") { return .secondary }
        return .green
    }
}
