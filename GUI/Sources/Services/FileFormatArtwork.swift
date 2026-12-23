// FileFormatArtwork.swift
// MiMiNavigator
// Copyright © 2026 Senatov. All rights reserved.

import AppKit
import UniformTypeIdentifiers

// MARK: - File format artwork
enum FileFormatArtwork {
    // MARK: - Registered type-specific icon
    static func registeredIcon(for ext: String, excludingGenericArchive: Bool = false) -> NSImage? {
        guard !ext.isEmpty, let type = UTType(filenameExtension: ext), !type.isDynamic else { return nil }
        let workspace = NSWorkspace.shared
        let image = workspace.icon(for: type)
        guard isSpecific(image, excludingGenericArchive: excludingGenericArchive) else { return nil }
        return image
    }

    // MARK: - Specific local icon
    static func specificFileIcon(for url: URL) -> NSImage? {
        let image = NSWorkspace.shared.icon(forFile: url.path)
        return isSpecific(image, excludingGenericArchive: false) ? image : nil
    }

    private static let genericDocument = pixels(of: NSWorkspace.shared.icon(for: .data))
    private static let genericArchive = pixels(of: NSWorkspace.shared.icon(for: .archive))

    // MARK: - Reject generic system icons
    private static func isSpecific(_ image: NSImage, excludingGenericArchive: Bool) -> Bool {
        guard let artwork = pixels(of: image), artwork != genericDocument else { return false }
        return !excludingGenericArchive || artwork != genericArchive
    }

    // MARK: - Compare one small rendition without requesting every IconServices size
    private static func pixels(of image: NSImage) -> Data? {
        let side = 32
        guard let source = SystemIconNormalizer.sourceImage(from: image, pixels: side),
              let context = SystemIconNormalizer.bitmapContext(pixelDimension: side),
              let data = context.data else { return nil }
        context.draw(source, in: CGRect(x: 0, y: 0, width: side, height: side))
        return Data(bytes: data, count: context.bytesPerRow * side)
    }

    // MARK: - Label for formats without registered artwork
    static func labelled(_ base: NSImage, extension ext: String) -> NSImage {
        let label = ext.uppercased()
        guard !label.isEmpty else { return base }
        let caption = String(label.prefix(6))
        let color = badgeColor(for: ext.lowercased())
        let image = NSImage(size: NSSize(width: 128, height: 128), flipped: false) { bounds in
            let art = NSRect(x: 8, y: 22, width: 112, height: 106)
            let scale = min(art.width / max(1, base.size.width), art.height / max(1, base.size.height))
            let fitted = NSSize(width: base.size.width * scale, height: base.size.height * scale)
            base.draw(in: NSRect(x: art.midX - fitted.width / 2, y: art.midY - fitted.height / 2,
                                 width: fitted.width, height: fitted.height))
            let badge = NSRect(x: 3, y: 1, width: 122, height: 44)
            color.setFill()
            NSBezierPath(roundedRect: badge, xRadius: 9, yRadius: 9).fill()
            let fontSize = min(CGFloat(36), 145 / CGFloat(caption.count))
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedSystemFont(ofSize: fontSize, weight: .bold),
                .foregroundColor: NSColor.white,
            ]
            let text = caption as NSString
            let size = text.size(withAttributes: attributes)
            text.draw(at: NSPoint(x: badge.midX - size.width / 2, y: badge.midY - size.height / 2),
                      withAttributes: attributes)
            return true
        }
        image.isTemplate = false
        return image
    }

    // MARK: - Stable format-family colors for small row icons
    private static func badgeColor(for ext: String) -> NSColor {
        let color: NSColor
        switch ext {
        case "rar": color = .systemPurple
        case "7z": color = .darkGray
        case "zip", "cbz": color = .systemBlue
        case "tar", "cpio", "xar": color = .systemBrown
        case "gz", "gzip", "tgz": color = .systemGreen
        case "bz2", "bzip2", "tbz", "tbz2": color = .systemOrange
        case "xz", "txz", "lzma", "tlz": color = .systemTeal
        case "lzo", "lz4", "zst", "zstd": color = .systemIndigo
        default: color = .systemBlue
        }
        return color.blended(withFraction: 0.30, of: .black) ?? color
    }
}
