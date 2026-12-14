import AppKit
import FileModelKit

// MARK: - Drag Geometry
extension DragNSView {
    // MARK: - File Hit Testing
    func fileAtWindowPoint(_ point: NSPoint) -> CustomFile? {
        if let gridFrames {
            // SwiftUI grid anchors use a top-left origin.
            let local = convert(point, from: nil)
            let gridPoint = CGPoint(x: local.x, y: bounds.height - local.y)
            return currentRows().first { gridFrames[$0.id]?.contains(gridPoint) == true }
        }
        // The pinned header covers document rows after scrolling.
        guard let scroll = fileScrollView,
              scroll.convert(scroll.bounds, to: nil).maxY - point.y >= TableHeaderStyle.visibleHeight
        else { return nil }
        return DragSelectionResolver.fileUnderCursor(windowPoint: point, scrollView: scroll, rows: currentRows())
    }

    func panelFrameInWindowCoordinates() -> NSRect {
        guard window != nil else { return .zero }
        return convert(bounds, to: nil)
    }

    func currentMouseScreenPoint(fallback: NSPoint) -> NSPoint {
        let mouseLocation = NSEvent.mouseLocation
        return mouseLocation == .zero ? fallback : mouseLocation
    }

    var isPrimaryMouseDown: Bool { NSEvent.pressedMouseButtons == 1 }

    var isResizeCursor: Bool {
        let cursor = NSCursor.current
        return cursor == .resizeLeftRight || cursor == .resizeLeft || cursor == .resizeRight
    }

    func shouldHandlePrimaryDrag(_ event: NSEvent) -> Bool {
        event.type == .leftMouseDragged && !event.modifierFlags.contains(.control)
    }

    func expandedBounds(tolerance: CGFloat) -> NSRect {
        bounds.insetBy(dx: -tolerance, dy: -tolerance)
    }

    func passedDragThreshold(from start: NSPoint, to current: NSPoint) -> Bool {
        hypot(current.x - start.x, current.y - start.y) >= DragNSViewUI.dragThreshold
    }
}
