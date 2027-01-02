import AppKit
import FileModelKit
import SwiftUI

// MARK: - Nested control with its own menu
struct FileMenuExclusion: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    // MARK: - Resolve the row's nested menu
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

extension View {
    // MARK: - File item menu
    func fileItemMenu(file: CustomFile, panel: FavPanelSide) -> some View {
        contextMenu { [weak file] in
            if let file { FileItemContextMenu(file: file, panelSide: panel) }
        }
        .overlayPreferenceValue(FileMenuExclusion.self) { anchor in
            GeometryReader { geometry in
                FileMenuSurface(file: file, panel: panel, exclusion: anchor.map { geometry[$0] })
            }
        }
    }
}

// MARK: - File menu surface
private struct FileMenuSurface: NSViewRepresentable {
    @Environment(AppState.self) private var state
    let file: CustomFile
    let panel: FavPanelSide
    let exclusion: CGRect?

    // MARK: - Create surface
    func makeNSView(context: Context) -> Surface { Surface() }

    // MARK: - Update the next opening only
    func updateNSView(_ view: Surface, context: Context) {
        view.exclusion = exclusion
        view.makeMenu = { [weak file, weak state, panel] option in
            guard let file, let state else { return nil }
            let content = FileMenuContent(file: file, panelSide: panel, state: state, option: option)
            log.debug("[ContextMenu] hosting panel=\(panel) files=\(content.files.count)")
            return NSHostingMenu(rootView: content.environment(state))
        }
    }

    // MARK: - Context clicks only
    final class Surface: NSView {
        override var isFlipped: Bool { true }
        var exclusion: CGRect?
        var makeMenu: ((Bool) -> NSMenu?)?

        // MARK: - Leave selection, dragging and scrolling to the row
        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let event = NSApp.currentEvent, event.type == .rightMouseDown
                || (event.type == .leftMouseDown && event.modifierFlags.contains(.control)) else { return nil }
            if let exclusion, exclusion.contains(convert(point, from: superview)) { return nil }
            return super.hitTest(point)
        }

        // MARK: - Keep the menu independent of the row's SwiftUI update cycle
        override func menu(for event: NSEvent) -> NSMenu? { makeMenu?(event.modifierFlags.contains(.option)) }
    }
}
