import AppKit

// MARK: - Menu tracking diagnostics
@MainActor
final class MenuTrackingDiagnostics: NSObject {
    static let shared = MenuTrackingDiagnostics()
    private var sessions: [ObjectIdentifier: Session] = [:]
    private var observing = false

    // MARK: - Session
    private final class Session {
        weak var menu: NSMenu?
        let id = String(UUID().uuidString.prefix(8))
        let started = DispatchTime.now()
        let activity: UUID
        var added = 0
        var removed = 0

        init(menu: NSMenu) {
            self.menu = menu
            activity = DiagnosticActivity.shared.begin("menu:\(id)")
        }
    }

    // MARK: - Observe tracking boundaries
    func start() {
        guard !observing else { return }
        observing = true
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(begin), name: NSMenu.didBeginTrackingNotification, object: nil)
        center.addObserver(self, selector: #selector(end), name: NSMenu.didEndTrackingNotification, object: nil)
    }

    // MARK: - Stop
    func stop() {
        observing = false
        NotificationCenter.default.removeObserver(self)
        for session in sessions.values { finish(session, outcome: "stopped") }
        sessions.removeAll()
    }

    // MARK: - Watch only the tracked menu without requesting its items
    @objc private func begin(_ note: Notification) {
        guard let menu = note.object as? NSMenu else { return }
        for (key, session) in sessions where session.menu == nil {
            sessions.removeValue(forKey: key)
            finish(session, outcome: "released")
        }
        let key = ObjectIdentifier(menu)
        guard sessions[key] == nil else { return }
        let session = Session(menu: menu)
        sessions[key] = session
        let center = NotificationCenter.default
        for name in [NSMenu.didAddItemNotification, NSMenu.didRemoveItemNotification] {
            center.addObserver(self, selector: #selector(changed), name: name, object: menu)
        }
        log.info("[MenuTracking] begin id=\(session.id) depth=\(sessions.count)")
    }

    // MARK: - Log the first structural change even if tracking never completes
    @objc private func changed(_ note: Notification) {
        guard let menu = note.object as? NSMenu, let session = sessions[ObjectIdentifier(menu)] else { return }
        let adding = note.name == NSMenu.didAddItemNotification
        if adding { session.added += 1 } else { session.removed += 1 }
        guard session.added + session.removed == 1 else { return }
        log.info("[MenuTracking] first-change id=\(session.id) action=\(adding ? "add" : "remove")")
    }

    // MARK: - End
    @objc private func end(_ note: Notification) {
        guard let menu = note.object as? NSMenu, let session = sessions.removeValue(forKey: ObjectIdentifier(menu)) else { return }
        for name in [NSMenu.didAddItemNotification, NSMenu.didRemoveItemNotification] {
            NotificationCenter.default.removeObserver(self, name: name, object: menu)
        }
        finish(session, outcome: "ended")
    }

    // MARK: - Close activity
    private func finish(_ session: Session, outcome: String) {
        let elapsed = (DispatchTime.now().uptimeNanoseconds - session.started.uptimeNanoseconds) / 1_000_000
        DiagnosticActivity.shared.end(session.activity, outcome: outcome)
        log.info("[MenuTracking] end id=\(session.id) outcome=\(outcome) elapsedMs=\(elapsed) added=\(session.added) removed=\(session.removed)")
    }
}
