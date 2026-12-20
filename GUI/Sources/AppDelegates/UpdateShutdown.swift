import AppKit

// MARK: - UpdateShutdown
/// AppKit can run a modal loop after terminateLater. Finish asynchronous work first.
@MainActor
final class UpdateShutdown {
    private(set) var running = false
    private(set) var ready = false

    // MARK: - Preserve state before the replacement helper starts its deadline
    func start(launch: () throws -> Void) throws {
        guard let state = AppStateProvider.shared, !state.isTerminating, !running else {
            throw CocoaError(.userCancelled)
        }
        log.info("[Shutdown] saving configuration before update")
        state.saveBeforeExit()
        try launch()
        running = true
        state.beginTermination()
        UpdateCoordinator.shared.stopChecks()
        log.info("[Shutdown] starting update cleanup")
        Task { @MainActor in
            await AppDelegate.performCleanupBeforeExit(state: state)
            finish(reason: "complete")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            self.finish(reason: "deadline")
        }
    }

    // MARK: - Enter synchronous termination only once
    private func finish(reason: String) {
        guard !ready else { return }
        ready = true
        log.info("[Shutdown] update cleanup finished reason=\(reason)")
        NSApplication.shared.terminate(nil)
    }
}
