import AppKit
import Synchronization

// MARK: - Main Loop Diagnostics
@MainActor
final class MainLoopDiagnostics: NSObject {
    static let shared = MainLoopDiagnostics()
    private var observer: CFRunLoopObserver?
    private var monitor: Any?
    private nonisolated static let lastPhase = Mutex((phase: CFOptionFlags(0), time: DispatchTime.now()))

    // MARK: - Observe Main Loop and Input Without Recording Keys or Positions
    func start() {
        guard observer == nil else { return }
        observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.allActivities.rawValue, true, 0) { _, activity in
            MainLoopDiagnostics.lastPhase.withLock { $0 = (activity.rawValue, .now()) }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .leftMouseUp, .rightMouseUp, .keyDown, .scrollWheel]) { event in
            let lag = Int((ProcessInfo.processInfo.systemUptime - event.timestamp) * 1000)
            let kind = "\(event.type):w\(event.windowNumber)"
            if event.type != .scrollWheel || event.phase == .began {
                DiagnosticActivity.shared.recordInput(kind)
            }
            if lag >= 250, event.timestamp > 0, event.type != .scrollWheel {
                log.warning("[InputLag] event=\(kind) queueMs=\(lag)")
            }
            return event
        }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification, NSWorkspace.sessionDidResignActiveNotification] {
            workspace.addObserver(self, selector: #selector(transition), name: name, object: nil)
        }
        for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification,
                     NSApplication.didChangeScreenParametersNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(transition), name: name, object: nil)
        }
    }

    // MARK: - Stop
    func stop() {
        if let observer { CFRunLoopObserverInvalidate(observer) }
        observer = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Power and Focus Changes
    @objc private func transition(_ note: Notification) {
        log.info("[MainLoop] event=\(note.name.rawValue) active=\(NSApp.isActive) key=\(NSApp.keyWindow?.windowNumber ?? 0) modal=\(NSApp.modalWindow?.windowNumber ?? 0)")
    }

    // MARK: - Snapshot Safe While AppKit Is Blocked
    nonisolated static func snapshot() -> String {
        let state = lastPhase.withLock { $0 }
        let phase: String = switch CFRunLoopActivity(rawValue: state.phase) {
        case .beforeSources: "sources"
        case .beforeTimers: "timers"
        case .beforeWaiting: "waiting"
        case .afterWaiting: "awake"
        case .entry: "entry"
        case .exit: "exit"
        default: "unknown"
        }
        let age = (DispatchTime.now().uptimeNanoseconds - state.time.uptimeNanoseconds) / 1_000_000
        return "loop=\(phase) phaseMs=\(age)"
    }
}
