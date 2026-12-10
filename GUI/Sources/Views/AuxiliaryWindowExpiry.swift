import AppKit

// MARK: - Auxiliary Window Expiry
@MainActor
final class AuxiliaryWindowExpiry {
    static let shared = AuxiliaryWindowExpiry()
    private let entries = NSMapTable<NSWindow, Entry>.weakToStrongObjects()
    private var monitor: Any?
    private var timer: Timer?
    private let timeout: TimeInterval = {
        #if DEBUG
        let override = UserDefaults.standard.double(forKey: "MiMiAuxiliaryWindowIdleSeconds")
        if override > 0 { return override }
        #endif
        return 15 * 60
    }()

    private init() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(windowWillClose), name: NSWindow.willCloseNotification, object: nil
        )
    }

    // MARK: - Track an Auxiliary Window
    func track(_ window: NSWindow, isBusy: @escaping () -> Bool = { false }) {
        entries.setObject(Entry(lastActivity: ProcessInfo.processInfo.systemUptime, isBusy: isBusy), forKey: window)
        guard timer == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [
            .leftMouseDown, .rightMouseDown, .otherMouseDown, .leftMouseDragged,
            .rightMouseDragged, .otherMouseDragged, .keyDown, .scrollWheel,
            .magnify, .rotate, .swipe
        ]) { [weak self] event in
            if let window = event.window ?? NSApp.keyWindow {
                self?.recordActivity(in: window)
            }
            return event
        }
        let timer = Timer(timeInterval: min(5, timeout), target: self, selector: #selector(closeIdleWindows), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .default)
        self.timer = timer
    }

    // MARK: - Record Activity
    func recordActivity(in window: NSWindow) {
        let owner = window.sheetParent ?? window
        entries.object(forKey: owner)?.lastActivity = ProcessInfo.processInfo.systemUptime
    }

    // MARK: - Remove Closed Window
    @objc private func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        entries.removeObject(forKey: window)
        stopIfEmpty()
    }

    // MARK: - Close Idle Windows
    @objc private func closeIdleWindows() {
        let now = ProcessInfo.processInfo.systemUptime
        for window in entries.keyEnumerator().allObjects.compactMap({ $0 as? NSWindow }) {
            guard let entry = entries.object(forKey: window) else { continue }
            if window.attachedSheet != nil || NSApp.modalWindow != nil || entry.isBusy() {
                entry.lastActivity = now
                continue
            }
            guard now - entry.lastActivity >= timeout else { continue }
            entry.lastActivity = now
            log.info("[WindowLifetime] closing idle auxiliary window id=\(window.frameAutosaveName) number=\(window.windowNumber)")
            window.performClose(nil)
        }
        stopIfEmpty()
    }

    // MARK: - Stop Monitoring Without Tracked Windows
    private func stopIfEmpty() {
        guard entries.keyEnumerator().nextObject() == nil else { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        timer?.invalidate()
        timer = nil
    }
}

// MARK: - Tracked Window Activity
@MainActor
private final class Entry {
    var lastActivity: TimeInterval
    let isBusy: () -> Bool

    init(lastActivity: TimeInterval, isBusy: @escaping () -> Bool) {
        self.lastActivity = lastActivity
        self.isBusy = isBusy
    }
}
