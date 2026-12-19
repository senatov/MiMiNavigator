import AppKit

// MARK: - Context Menu Icon
@MainActor
enum ContextMenuIcon {
    private static var images: [String: NSImage] = [:]

    // MARK: - Original artwork for SwiftUI and AppKit
    static func image(_ name: String, quick: Bool = false) -> NSImage {
        let key = quick ? "quick:" + name : name
        if let cached = images[key] { return cached }
        let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)
            ?? NSImage(systemSymbolName: "circle.fill", accessibilityDescription: nil)!
        let glyph = symbol.withSymbolConfiguration(.init(pointSize: quick ? 16 : 13, weight: quick ? .light : .semibold)) ?? symbol
        let ink = quick && name == "info.circle" ? NSColor.systemTeal : color(for: name)
        // A non-template drawing keeps AppKit from replacing the palette with menu text color.
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { bounds in
            let drawingArea = quick ? bounds.insetBy(dx: 2, dy: 2) : bounds
            let scale = min(1, drawingArea.width / glyph.size.width, drawingArea.height / glyph.size.height)
            let size = NSSize(width: glyph.size.width * scale, height: glyph.size.height * scale)
            let rect = NSRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2, width: size.width, height: size.height)
            glyph.draw(in: rect)
            let dark = NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let solid = ink.usingColorSpace(.sRGB) ?? ink
            let tint = solid.blended(withFraction: dark ? 0.30 : 0.24, of: dark ? .white : .black) ?? solid
            let muted = quick ? tint.blended(withFraction: 0.34, of: dark ? .lightGray : .darkGray) : nil
            (muted ?? tint).setFill()
            bounds.fill(using: .sourceAtop)
            return true
        }
        image.isTemplate = false
        images[key] = image
        return image
    }

    // MARK: - Semantic colors
    private static func color(for symbol: String) -> NSColor {
        switch symbol {
        case "trash", "xmark", "star.slash.fill": .systemRed
        case "scissors", "xmark.square", "minus.circle", "minus.square", "eject": .systemPink
        case "bolt.slash", "arrow.right.to.line", "pencil", "text.line.first.and.arrowtriangle.forward",
             "archivebox", "doc.zipper", "cloud.fill", "calendar", "lock.shield": .systemOrange
        case "star.fill", "sparkles", "wand.and.stars", "folder.badge.plus": .systemYellow
        case "terminal", "apple.terminal.fill", "checkmark", "checkmark.square", "checklist",
             "plus.square", "doc.badge.plus", "network", "calendar.badge.plus", "externaldrive.badge.icloud": .systemGreen
        case "arrowshape.turn.up.right", "arrowshape.turn.up.left.fill", "arrowshape.turn.up.right.fill", "arrow.right.doc.on.clipboard", "rectangle.split.2x1", "arrow.clockwise",
             "arrow.left.arrow.right.square", "arrow.right", "person.2", "textformat.abc": .systemTeal
        case "link", "square.and.arrow.up", "antenna.radiowaves.left.and.right", "clock",
             "arrow.up.right.square", "plus.square.on.square", "text.bubble": .systemPurple
        case "mappin.and.ellipse", "film", "waveform", "calendar.badge.clock", "tag", "photo.fill", "arrow.up.arrow.down": .systemPink
        case "clipboard", "doc.on.clipboard", "eye", "number", "curlybraces", "text.magnifyingglass", "text.alignleft",
             "arrow.triangle.2.circlepath", "chevron.left.forwardslash.chevron.right", "tablecells",
             "folder.badge.gearshape", "person", "arrow.left", "square.stack.3d.up": .systemIndigo
        case "folder.fill.badge.gearshape", "square.stack", "externaldrive", "internaldrive", "gearshape", "eye.slash",
             "arrow.counterclockwise", "ellipsis", "rectangle.compress.vertical": .systemBrown
        case "point.topleft.down.to.point.bottomright.curvepath", "folder.fill", "photo", "doc.plaintext", "icloud", "link.badge.plus",
             "rectangle.split.3x1", "arrow.left.and.right.text.vertical", "scope": .systemCyan
        default: .systemBlue
        }
    }
}
