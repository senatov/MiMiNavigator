// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Main-actor lease preventing foreground operations from sharing one ProgressPanel.

import Foundation

// MARK: - Progress Operation Error
enum ProgressOperationError: LocalizedError {
    case alreadyInProgress(String)
    var errorDescription: String? {
        String(localized: "Another operation is already in progress. Wait for it to finish or cancel it before starting a new one.", comment: "Progress operation gate rejection message")
    }
}

// MARK: - Progress Operation Lease
struct ProgressOperationLease: Sendable {
    fileprivate let token: UUID?
    fileprivate let operation: String
}

// MARK: - Progress Operation Gate
@MainActor
final class ProgressOperationGate {
    static let shared = ProgressOperationGate()
    private var activeLease: ProgressOperationLease?
    private init() {}
    var isActive: Bool {
        guard ProgressPanel.background == nil else { return false }
        return activeLease != nil || ProgressPanel.shared.hasActiveOperation
    }
    var activeOperation: String? {
        guard ProgressPanel.background == nil else { return nil }
        if let activeLease { return activeLease.operation }
        return ProgressPanel.shared.hasActiveOperation ? ProgressPanel.shared.operationKey : nil
    }

    // MARK: - Acquire
    func acquire(
        _ operation: String,
        scope: InAppNotice.Scope = .main,
        reportsRejection: Bool = true
    ) -> ProgressOperationLease? {
        if ProgressPanel.background != nil {
            return ProgressOperationLease(token: nil, operation: operation)
        }
        guard activeLease == nil, !ProgressPanel.shared.hasActiveOperation else {
            if reportsRejection { reportRejection(for: operation, scope: scope) }
            return nil
        }
        let lease = ProgressOperationLease(token: UUID(), operation: operation)
        activeLease = lease
        return lease
    }

    // MARK: - Release
    func release(_ lease: ProgressOperationLease) {
        guard let token = lease.token, activeLease?.token == token else { return }
        activeLease = nil
    }

    // MARK: - Rejection
    func rejectionError(for operation: String) -> ProgressOperationError {
        .alreadyInProgress(activeOperation ?? operation)
    }
    func reportRejection(for operation: String, scope: InAppNotice.Scope = .main) {
        let error = rejectionError(for: operation)
        log.warning("[Progress] reject \(operation); active=\(activeOperation ?? "unknown")")
        InAppNoticeCenter.shared.showBanner(
            title: String(localized: "Operation already in progress", comment: "Progress operation gate banner title"),
            message: error.localizedDescription,
            scope: scope,
            suppressTransientPresentation: false
        )
    }
}
