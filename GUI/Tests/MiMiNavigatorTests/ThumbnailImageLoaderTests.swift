import AppKit
import SwiftUI
import CoreGraphics
import ImageIO
import XCTest

@testable import MiMiNavigator

// MARK: - Thumbnail Image Loader Tests
@MainActor
final class ThumbnailImageLoaderTests: XCTestCase {
    // MARK: - Mismatched Extension
    func testJPEGContentWithPNGExtensionProducesBoundedThumbnail() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: url) }
        let context = try XCTUnwrap(CGContext(data: nil, width: 160, height: 80, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 160, height: 80))
        let image = try XCTUnwrap(context.makeImage())
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let loaded = await ThumbnailImageLoader.image(for: url, pixelEdge: 64)
        let thumbnail = try XCTUnwrap(loaded)
        XCTAssertLessThanOrEqual(thumbnail.size.width, 64)
        XCTAssertLessThanOrEqual(thumbnail.size.height, 64)
        XCTAssertGreaterThan(thumbnail.size.width, thumbnail.size.height)
    }
}

// MARK: - Context Menu Icon Tests
@MainActor
final class ContextMenuIconTests: XCTestCase {
    // MARK: - Panel symbols
    func testPanelSymbolsAreAvailable() {
        let names = FileAction.allCases.map(\.systemImage) + DirectoryAction.allCases.map(\.systemImage)
            + PanelBackgroundAction.allCases.map(\.systemImage) + MultiSelectionAction.allCases.map(\.systemImage)
        for name in Set(names) {
            XCTAssertNotNil(NSImage(systemSymbolName: name, accessibilityDescription: nil), name)
            XCTAssertFalse(ContextMenuIcon.image(name).isTemplate, name)
        }
    }

    // MARK: - Color separation in both appearances
    func testActionColorsSurviveDrawing() throws {
        for mode in [NSAppearance.Name.aqua, .darkAqua] {
            let appearance = try XCTUnwrap(NSAppearance(named: mode))
            appearance.performAsCurrentDrawingAppearance {
                var colors = Set<String>()
                for symbol in ["trash", "pencil", "doc.on.doc", "checklist", "square.and.arrow.up"] {
                    guard let ink = sampledColor(of: symbol) else {
                        XCTFail("No visible pixels for \(symbol)")
                        continue
                    }
                    XCTAssertGreaterThan(ink.saturationComponent, 0.15, symbol)
                    colors.insert(String(format: "%.2f", ink.hueComponent))
                }
                XCTAssertEqual(colors.count, 5)
            }
        }
    }

    // MARK: - Sample an opaque pixel
    private func sampledColor(of symbol: String) -> NSColor? {
        guard let data = ContextMenuIcon.image(symbol).tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: data) else { return nil }
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                if let pixel = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), pixel.alphaComponent > 0.7 {
                    return pixel
                }
            }
        }
        return nil
    }

    // MARK: - Native menu conversion
    func testNestedMenusAndTabCommandsKeepOriginalImages() throws {
        var duplicated = false
        let root = Color.clear.contentShape(Rectangle()).contextMenu {
            TabContextMenu(tab: TabItem(url: URL(fileURLWithPath: "/tmp")), isOnlyTab: false, tabCount: 2,
                onClose: {}, onCloseOthers: {}, onCloseToRight: {}, onDuplicate: { duplicated = true })
            MultiSelectionContextMenu(markedCount: 2, panelSide: .left, isOptionHeld: false) { _ in }
            Menu(contextTitle: "Selection", systemImage: "checklist") {
                Button(contextTitle: "Select by Mask…", systemImage: "text.magnifyingglass") {}
            }
        }
        let host = NSHostingView(rootView: root)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 160, height: 80), styleMask: .titled, backing: .buffered, defer: false)
        window.contentView = host
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        host.layoutSubtreeIfNeeded()
        let event = try XCTUnwrap(NSEvent.mouseEvent(with: .rightMouseDown, location: NSPoint(x: 40, y: 30), modifierFlags: [],
            timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
        let menu = try XCTUnwrap(host.hitTest(event.locationInWindow)?.menu(for: event) ?? host.menu(for: event))
        for title in ["Close Tab", "Duplicate Tab", "File Operations", "Selection"] {
            XCTAssertEqual(menu.item(withTitle: title)?.image?.isTemplate, false, title)
        }
        let selection = try XCTUnwrap(menu.item(withTitle: "Selection")?.submenu)
        XCTAssertEqual(selection.item(at: 0)?.image?.isTemplate, false)
        let operations = try XCTUnwrap(menu.item(withTitle: "File Operations")?.submenu)
        for item in operations.items where !item.isSeparatorItem {
            XCTAssertEqual(item.image?.isTemplate, false, item.title)
        }
        menu.performActionForItem(at: try XCTUnwrap(menu.items.firstIndex { $0.title == "Duplicate Tab" }))
        XCTAssertTrue(duplicated)
    }
}
