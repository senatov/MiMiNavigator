import AppKit
import FileModelKit

// MARK: - Drop Receiver
@MainActor
final class DropNSView: NSView {
    weak var appState: AppState?
    weak var dragDropManager: DragDropManager?
    private var cachedSequence: Int?
    private var cachedChangeCount: Int?
    private var cachedURLs: [URL] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes(PasteboardURLResolver.fileURLPasteboardTypes)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    // MARK: - Route Only File Panel Drags
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard super.hitTest(point) != nil, let superview, let window, let appState, let manager = dragDropManager else { return nil }
        switch NSApp.currentEvent?.type {
        case .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            break
        default:
            guard !manager.draggedFiles.isEmpty else { return nil }
        }
        return manager.target(at: superview.convert(point, to: nil), in: window, appState: appState) == nil ? nil : self
    }

    // MARK: - External Payload
    private func urls(_ sender: NSDraggingInfo) -> [URL] {
        let board = sender.draggingPasteboard
        if cachedSequence != sender.draggingSequenceNumber || cachedChangeCount != board.changeCount {
            cachedSequence = sender.draggingSequenceNumber
            cachedChangeCount = board.changeCount
            cachedURLs = PasteboardURLResolver.resolve(from: board)
        }
        return cachedURLs
    }

    // MARK: - Resolve Destination
    private func destination(_ sender: NSDraggingInfo) -> PanelDropTarget? {
        guard let window, let appState, let manager = dragDropManager else { return nil }
        let target = manager.target(at: sender.draggingLocation, in: window, appState: appState)
        manager.setDropTarget(target)
        return target
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        draggingUpdated(sender)
    }

    // MARK: - Update Hover
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let manager = dragDropManager, destination(sender) != nil else { return [] }
        let mask = sender.draggingSourceOperationMask
        if !manager.draggedFiles.isEmpty {
            return mask.contains(.move) ? .move : mask.intersection(.copy)
        }
        guard !urls(sender).isEmpty else { return [] }
        return mask.contains(.copy) ? .copy : mask.intersection(.generic)
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        !draggingUpdated(sender).isEmpty
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        clearHover()
    }

    // MARK: - Clear Hover
    private func clearHover() {
        cachedSequence = nil
        cachedURLs = []
        dragDropManager?.setDropTarget(nil)
    }

    // MARK: - Accept Drop
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        defer { clearHover() }
        guard let manager = dragDropManager, let target = destination(sender) else { return false }
        let source = manager.dragSourcePanelSide
        let files = source == nil
            ? urls(sender).map { CustomFile(url: $0, resourceValues: URLResourceValues()) }
            : manager.draggedFiles
        let accepted = manager.prepareTransfer(files: files, to: target.url, from: source)
        if accepted && source == nil { appState?.focusedPanel = target.side }
        return accepted
    }
}
