import AppKit

// MARK: - Dialog Placement
@MainActor
enum DialogPlacement {
    // MARK: - Current Click
    static var click: NSPoint? {
        guard let event = NSApp.currentEvent,
              [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp].contains(event.type),
              ProcessInfo.processInfo.systemUptime - event.timestamp < 1 else { return nil }
        return event.window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
    }

    // MARK: - Prepare the Shared Panel Before a Color Well Activates
    static func prepareColorPanel(for event: NSEvent) {
        guard event.type == .leftMouseDown, let window = event.window,
              !(window is NSColorPanel), let content = window.contentView else { return }
        let point = content.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow
        var view = content.hitTest(point)
        while let current = view {
            if let well = current as? NSColorWell, well.isEnabled {
                place(NSColorPanel.shared, near: window.convertPoint(toScreen: event.locationInWindow))
                return
            }
            view = current.superview
        }
    }

    // MARK: - Place on Invoking Display
    static func place(_ window: NSWindow, near point: NSPoint) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) else { return }
        let bounds = screen.visibleFrame.insetBy(dx: 8, dy: 8)
        let size = NSSize(width: min(window.frame.width, bounds.width), height: min(window.frame.height, bounds.height))
        window.setFrame(frame(size: size, near: point, in: bounds), display: false)
    }

    // MARK: - Prefer Below, Then Above or Beside the Control
    static func frame(size: NSSize, near point: NSPoint, in bounds: NSRect) -> NSRect {
        let gap: CGFloat = 22
        let below = point.y - gap - size.height
        let above = point.y + gap
        var x = point.x - size.width / 2
        var y = below
        if below < bounds.minY {
            if above + size.height <= bounds.maxY {
                y = above
            } else {
                y = point.y - size.height / 2
                x = point.x + gap + size.width <= bounds.maxX ? point.x + gap : point.x - gap - size.width
            }
        }
        x = max(bounds.minX, min(x.rounded(), bounds.maxX - size.width))
        y = max(bounds.minY, min(y.rounded(), bounds.maxY - size.height))
        return NSRect(origin: NSPoint(x: x, y: y), size: size)
    }
}
