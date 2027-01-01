import AppKit

// MARK: - Background File Operations
extension ProgressPanel {
    // MARK: - Run
    static func runFileOperation(
        inBackground: Bool,
        historyOnly: Bool = false,
        requiresProgress: Bool = false,
        operation: FileOperationOutcomePresenter.Operation,
        action: () async -> Void
    ) async {
        // History-only silence applies to genuine background operations only.
        // A foreground operation must run without a TaskLocal panel so the engine's
        // showPanel reaches the foreground panel and show() presents the window;
        // previously sub-threshold copies installed a history-only panel here and
        // show() early-returned, so no progress window ever appeared.
        if historyOnly && !requiresProgress && inBackground {
            await $background.withValue(ProgressPanel(isBackground: true, historyOnly: true)) {
                await action()
            }
            return
        }
        guard inBackground || (historyOnly && requiresProgress) else {
            await action()
            return
        }
        let progress = ProgressPanel(isBackground: true)
        backgroundWindows[ObjectIdentifier(progress)] = progress
        await $background.withValue(progress) {
            progress.show(icon: operation.icon, title: operation.actionTitle, status: "Starting…")
            progress.actionButton?.isEnabled = false
            await action()
            if !progress.isFinished {
                progress.finish(success: false, message: "Operation ended without a result.", autoClose: false)
            }
        }
    }

    // MARK: - Record Result
    static func recordBackgroundResult(success: Bool, title: String, details: String?) {
        guard let background, !background.historyOnly else { return }
        background.appendLog(title)
        if let details, !details.isEmpty { background.appendLog(details) }
        if !background.isFinished {
            background.finish(success: success, message: title, autoClose: success)
        }
    }
}
