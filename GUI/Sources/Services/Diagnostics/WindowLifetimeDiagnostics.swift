#if DEBUG
import AppKit

// MARK: - Window Lifetime Diagnostics
@MainActor
final class WindowLifetimeDiagnostics {
    static let shared = WindowLifetimeDiagnostics()
    private let tracked = NSMapTable<NSWindow, WindowProbe>.weakToStrongObjects()
    private var previousHiddenWindows: [String] = []

    // MARK: - Start Observing
    func start() {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(windowBecameKey), name: NSWindow.didBecomeKeyNotification, object: nil)
        center.addObserver(self, selector: #selector(windowWillClose), name: NSWindow.willCloseNotification, object: nil)
    }

    // MARK: - Stop Observing
    func stop() {
        NotificationCenter.default.removeObserver(self)
        tracked.removeAllObjects()
        previousHiddenWindows.removeAll()
    }

    // MARK: - Track Dialog Model
    func trackModel(_ model: AnyObject, for window: NSWindow) {
        tracked.setObject(WindowProbe(window: window, model: model), forKey: window)
    }

    // MARK: - Record Hidden Windows
    func recordHiddenWindows(_ windows: [NSWindow]) {
        let entries = windows
            .filter { !$0.isVisible && $0.contentView != nil }
            .map { "\(Self.describe($0)) minimized=\($0.isMiniaturized)" }
            .sorted()
        guard entries != previousHiddenWindows else { return }
        previousHiddenWindows = entries
        log.debug("[WindowLifetime] hidden windows with content: \(entries)")
    }

    // MARK: - Capture Hosted Content
    @objc private func windowBecameKey(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        if let probe = tracked.object(forKey: window) {
            probe.updateContent(from: window)
        } else {
            tracked.setObject(WindowProbe(window: window), forKey: window)
        }
    }

    // MARK: - Check After Close
    @objc private func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        let probe = tracked.object(forKey: window) ?? WindowProbe(window: window)
        probe.updateContent(from: window)
        tracked.removeObject(forKey: window)
        let description = Self.describe(window)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            log.debug("[WindowLifetime] after close \(description) \(probe.summary)")
        }
    }

    // MARK: - Describe Window Without Document Title
    private static func describe(_ window: NSWindow) -> String {
        let autosaveName = window.frameAutosaveName
        let label = autosaveName.isEmpty ? (window.identifier?.rawValue ?? "-") : autosaveName
        return "\(type(of: window))#\(window.windowNumber) label=\(label)"
    }
}

// MARK: - Weak Window Probe
@MainActor
private final class WindowProbe {
    private weak var window: NSWindow?
    private weak var content: NSView?
    private weak var model: AnyObject?
    private var trackedContent = false
    private let trackedModel: Bool

    init(window: NSWindow, model: AnyObject? = nil) {
        self.window = window
        self.model = model
        trackedModel = model != nil
        updateContent(from: window)
    }

    // MARK: - Remember Content Before Delegate Detaches It
    func updateContent(from window: NSWindow) {
        guard let content = window.contentView else { return }
        self.content = content
        trackedContent = true
    }

    var summary: String {
        "windowAlive=\(window != nil) contentAlive=\(state(content, tracked: trackedContent)) modelAlive=\(state(model, tracked: trackedModel))"
    }

    // MARK: - Format Probe Result
    private func state(_ object: AnyObject?, tracked: Bool) -> String {
        guard tracked else { return "untracked" }
        return String(object != nil)
    }
}
#endif
