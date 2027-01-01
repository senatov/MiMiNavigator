// PanelMetadataFormatterTests.swift
// MiMiNavigatorTests
//
// Description: Regression tests for panel date formatting — the system format
//   must always render a FULL year (a 2-digit year caused user complaints).

import Foundation
import XCTest
@testable import MiMiNavigator

// MARK: - Panel Metadata Formatter Tests

@MainActor
final class PanelMetadataFormatterTests: XCTestCase {

    func testSystemDateFormatIncludesFullYear() {
        let date = Date(timeIntervalSince1970: 0) // 01.01.1970 UTC
        let formatted = PanelMetadataFormatter.date(date, format: "system")
        XCTAssertTrue(formatted.contains("1970"), "System format must show the full year, got: \(formatted)")
        // Fixed numeric shape dd.MM.yyyy HH:mm — no month names, no AM/PM, any timezone.
        let numericPattern = #"^\d{2}\.\d{2}\.\d{4} \d{2}:\d{2}$"#
        XCTAssertNotNil(formatted.range(of: numericPattern, options: .regularExpression),
                        "System format must be numeric dd.MM.yyyy HH:mm, got: \(formatted)")
    }

    func testLongDateFormatIncludesFullYear() {
        let date = Date(timeIntervalSince1970: 0)
        let formatted = PanelMetadataFormatter.date(date, format: "long")
        XCTAssertTrue(formatted.contains("1970"), "Long format must show the full year, got: \(formatted)")
    }

    func testISODateFormatIncludesFullYear() {
        let date = Date(timeIntervalSince1970: 0)
        let formatted = PanelMetadataFormatter.date(date, format: "iso")
        XCTAssertTrue(formatted.hasPrefix("1970-01-01"), "ISO format must start with the full year, got: \(formatted)")
    }

    func testUnknownFormatFallsBackToFullYear() {
        let date = Date(timeIntervalSince1970: 0)
        let formatted = PanelMetadataFormatter.date(date, format: "nonexistent-style")
        XCTAssertTrue(formatted.contains("1970"), "Fallback format must show the full year, got: \(formatted)")
        let numericPattern = #"^\d{2}\.\d{2}\.\d{4} \d{2}:\d{2}$"#
        XCTAssertNotNil(formatted.range(of: numericPattern, options: .regularExpression),
                        "Fallback must be numeric dd.MM.yyyy HH:mm, got: \(formatted)")
    }

    func testSecondsFormatIncludesSeconds() {
        let date = Date(timeIntervalSince1970: 0)
        let formatted = PanelMetadataFormatter.date(date, format: "seconds")
        let pattern = #"^\d{2}\.\d{2}\.\d{4} \d{2}:\d{2}:\d{2}$"#
        XCTAssertNotNil(formatted.range(of: pattern, options: .regularExpression),
                        "Seconds format must be dd.MM.yyyy HH:mm:ss, got: \(formatted)")
    }

    func testDateOnlyFormatHasNoTime() {
        let date = Date(timeIntervalSince1970: 0)
        let formatted = PanelMetadataFormatter.date(date, format: "dateOnly")
        let pattern = #"^\d{2}\.\d{2}\.\d{4}$"#
        XCTAssertNotNil(formatted.range(of: pattern, options: .regularExpression),
                        "Date-only format must be dd.MM.yyyy, got: \(formatted)")
    }

    func testShortFormatUsesTwoDigitYear() {
        let date = Date(timeIntervalSince1970: 0)
        let formatted = PanelMetadataFormatter.date(date, format: "short")
        let pattern = #"^\d{2}\.\d{2}\.\d{2} \d{2}:\d{2}$"#
        XCTAssertNotNil(formatted.range(of: pattern, options: .regularExpression),
                        "Short format must be dd.MM.yy HH:mm, got: \(formatted)")
    }

    func testRemovedMediumFormatFallsBackToNumeric() {
        // "medium" was removed from the picker (locale month names); a saved
        // preference with that value must degrade to the numeric system format.
        let date = Date(timeIntervalSince1970: 0)
        let formatted = PanelMetadataFormatter.date(date, format: "medium")
        let pattern = #"^\d{2}\.\d{2}\.\d{4} \d{2}:\d{2}$"#
        XCTAssertNotNil(formatted.range(of: pattern, options: .regularExpression),
                        "Removed medium format must fall back to numeric, got: \(formatted)")
    }
}
