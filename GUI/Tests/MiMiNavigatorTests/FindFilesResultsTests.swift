import AppKit
import FindFilesKit
import Foundation
import SwiftUI
import XCTest

@testable import MiMiNavigator

// MARK: - Find Files Results Tests
@MainActor
final class FindFilesResultsTests: XCTestCase {
    // MARK: - Selection Contrast
    func testSelectedForegroundHasSystemContrastInActiveAndInactiveWindows() {
        let result = makeResult()
        let base = ColorTheme.defaultTheme.columnNameColor
        let active = FindFilesResultCellStyle(theme: .defaultTheme, isSelected: true, isWindowKey: true)
        let inactive = FindFilesResultCellStyle(theme: .defaultTheme, isSelected: true, isWindowKey: false)
        let appearances = [NSAppearance.Name.aqua, .darkAqua].compactMap { NSAppearance(named: $0) }
        for appearance in appearances {
            appearance.performAsCurrentDrawingAppearance {
                let activeForeground = NSColor(active.foreground(base, for: result))
                let inactiveForeground = NSColor(inactive.foreground(base, for: result))
                XCTAssertGreaterThanOrEqual(contrast(activeForeground, .selectedContentBackgroundColor), 4.0, "Active selection in \(appearance.name)")
                XCTAssertGreaterThanOrEqual(contrast(inactiveForeground, .unemphasizedSelectedContentBackgroundColor), 4.0, "Inactive selection in \(appearance.name)")
                XCTAssertEqual(colorDistance(inactiveForeground, .controlTextColor), 0, "Inactive selection must not inherit selected background style in \(appearance.name)")
            }
        }
    }

    func testUnselectedThemeColorAndPasswordStateArePreserved() throws {
        let plain = makeResult()
        let protected = makeResult(password: true)
        let base = ColorTheme.defaultTheme.columnSizeColor
        let style = FindFilesResultCellStyle(theme: .defaultTheme, isSelected: false, isWindowKey: true)
        let actual = try XCTUnwrap(NSColor(style.foreground(base, for: plain)).usingColorSpace(.sRGB))
        let expected = try XCTUnwrap(NSColor(base).usingColorSpace(.sRGB))
        XCTAssertEqual(actual.redComponent, expected.redComponent, accuracy: 0.001)
        XCTAssertEqual(actual.greenComponent, expected.greenComponent, accuracy: 0.001)
        XCTAssertEqual(actual.blueComponent, expected.blueComponent, accuracy: 0.001)
        let protectedActual = try XCTUnwrap(NSColor(style.foreground(base, for: protected)).usingColorSpace(.sRGB))
        let protectedExpected = try XCTUnwrap(NSColor(Color.red).usingColorSpace(.sRGB))
        XCTAssertEqual(protectedActual.redComponent, protectedExpected.redComponent, accuracy: 0.001)
        XCTAssertEqual(protectedActual.greenComponent, protectedExpected.greenComponent, accuracy: 0.001)
        XCTAssertEqual(protectedActual.blueComponent, protectedExpected.blueComponent, accuracy: 0.001)
        XCTAssertEqual(style.background(for: protected), Color.red.opacity(0.18))
        XCTAssertEqual(style.background(for: plain), .clear)
    }

    // MARK: - Rendering
    func testSelectedSizeCellRendersExpectedForegroundOverSelection() throws {
        let result = makeResult(size: 88_100_000)
        let style = FindFilesResultCellStyle(theme: .defaultTheme, isSelected: true, isWindowKey: true)
        let cell = FindFilesResultSizeCell(result: result, style: style)
            .frame(width: 220, height: 28)
            .background(Color(nsColor: .selectedContentBackgroundColor))
        let renderer = ImageRenderer(content: cell.environment(\.displayScale, 2.0))
        renderer.scale = 2
        let image = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
        let expected = try XCTUnwrap(NSColor(style.foreground(ColorTheme.defaultTheme.columnSizeColor, for: result)).usingColorSpace(.sRGB))
        var matchingPixels = 0
        for x in 0..<image.pixelsWide {
            for y in 0..<image.pixelsHigh {
                guard let pixel = image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                if colorDistance(pixel, expected) < 0.30 { matchingPixels += 1 }
            }
        }
        XCTAssertGreaterThan(matchingPixels, 10, "Selected text must render in the contrasting foreground color")
    }

    // MARK: - Size Measurement
    func testSizeAutofitFitsTheExactDisplayedValues() throws {
        let sizes: [Int64] = [0, 83, 305, 293_000, 80_400_000, 88_100_000, 12_345_678_901]
        let results = sizes.map { makeResult(size: $0) }
        let widths = FindFilesResultsSizing.measure(results)
        let width = try XCTUnwrap(widths["Size"])
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        let required = results.map { result -> CGFloat in
            let text = formatter.string(fromByteCount: result.fileSize)
            XCTAssertEqual(FindFilesResultsSizing.formatSize(result.fileSize), text)
            return ceil((text as NSString).size(withAttributes: [.font: font]).width) + 22
        }.max() ?? 0
        XCTAssertGreaterThanOrEqual(width, required)
        XCTAssertGreaterThanOrEqual(width, 90)
        XCTAssertLessThanOrEqual(width, 160)
    }

    // MARK: - Location And Match Content
    func testArchiveLocationOmitsEmojiAndRetainsFullDetail() {
        let url = URL(fileURLWithPath: "/tmp/backup.zip/Documents/file.txt")
        let result = FindFilesResult(
            fileURL: url,
            isInsideArchive: true,
            archivePath: "/tmp/backup.zip",
            knownSize: 100,
            knownDate: Date(timeIntervalSince1970: 0)
        )
        let location = FindFilesResultsSizing.displayedLocation(for: result)
        let detail = FindFilesResultsSizing.detailText(for: result)
        XCTAssertEqual(location, "[backup.zip] /tmp/backup.zip/Documents")
        XCTAssertFalse(location.contains("📦"))
        XCTAssertTrue(detail.contains("/tmp/backup.zip"))
        XCTAssertTrue(detail.contains(url.path))
        XCTAssertFalse(detail.contains("?"))
    }

    func testMatchTextDistinguishesContentAndNameOnlyResults() {
        let match = makeResult(match: "needle", line: 42)
        let nameOnly = makeResult()
        let protected = makeResult(password: true)
        XCTAssertEqual(FindFilesResultsSizing.matchText(for: match), "L42: needle")
        XCTAssertNil(FindFilesResultsSizing.matchText(for: nameOnly))
        XCTAssertEqual(FindFilesResultsSizing.matchText(for: protected), L10n.FindFiles.passwordProtected)
    }

    // MARK: - Match Column State
    func testMatchColumnAutoHideDoesNotOverrideManualVisibility() {
        let hidden = FindFilesResultsSizing.matchColumnVisibility(current: .visible, autoHidden: false, hasDetails: false)
        XCTAssertEqual(hidden.visibility, .hidden)
        XCTAssertTrue(hidden.autoHidden)
        let restored = FindFilesResultsSizing.matchColumnVisibility(
            current: hidden.visibility,
            autoHidden: hidden.autoHidden,
            hasDetails: true
        )
        XCTAssertEqual(restored.visibility, .visible)
        XCTAssertFalse(restored.autoHidden)
        let manual = FindFilesResultsSizing.matchColumnVisibility(current: .hidden, autoHidden: false, hasDetails: true)
        XCTAssertEqual(manual.visibility, .hidden)
        XCTAssertFalse(manual.autoHidden)
        let manualWithoutDetails = FindFilesResultsSizing.matchColumnVisibility(current: .hidden, autoHidden: false, hasDetails: false)
        XCTAssertEqual(manualWithoutDetails.visibility, .hidden)
        XCTAssertFalse(manualWithoutDetails.autoHidden)
    }

    // MARK: - Test Result
    private func makeResult(
        size: Int64 = 1024,
        match: String? = nil,
        line: Int? = nil,
        password: Bool = false
    ) -> FindFilesResult {
        FindFilesResult(
            fileURL: URL(fileURLWithPath: "/tmp/file.txt"),
            matchContext: match,
            lineNumber: line,
            knownSize: size,
            knownDate: Date(timeIntervalSince1970: 0),
            isPasswordProtected: password
        )
    }

    // MARK: - Color Helpers
    private func contrast(_ first: NSColor, _ second: NSColor) -> CGFloat {
        let a = luminance(first)
        let b = luminance(second)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    private func luminance(_ color: NSColor) -> CGFloat {
        let rgb = color.usingColorSpace(.sRGB) ?? color
        return 0.2126 * linear(rgb.redComponent) + 0.7152 * linear(rgb.greenComponent) + 0.0722 * linear(rgb.blueComponent)
    }

    private func linear(_ component: CGFloat) -> CGFloat {
        component <= 0.04045 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4)
    }

    private func colorDistance(_ first: NSColor, _ second: NSColor) -> CGFloat {
        let a = first.usingColorSpace(.sRGB) ?? first
        let b = second.usingColorSpace(.sRGB) ?? second
        return abs(a.redComponent - b.redComponent)
            + abs(a.greenComponent - b.greenComponent)
            + abs(a.blueComponent - b.blueComponent)
    }
}
