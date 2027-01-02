// PanelMetadataFormatterTests.swift
// MiMiNavigatorTests
//
// Description: Regression tests for panel metadata and keyboard interaction policy.

import FileModelKit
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

    func testShallowDirectorySizeIsApproximateAndExactSizeIsNot() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = CustomFile(path: directory.path)
        file.cachedShallowSize = 3_221_225_472
        let shallow = PanelMetadataFormatter.size(for: file, format: "binary")
        XCTAssertTrue(shallow.hasPrefix("~"), "Shallow estimate must be visibly approximate: \(shallow)")
        file.cachedDirectorySize = 4_000_000_000
        let exact = PanelMetadataFormatter.size(for: file, format: "binary")
        XCTAssertFalse(exact.hasPrefix("~"), "Exact size must not carry the estimate marker: \(exact)")
    }
}

// MARK: - Panel Keyboard Policy Tests

@MainActor
final class PanelKeyboardPolicyTests: XCTestCase {
    func testNewFolderBypassesTextResponderRegardlessOfSelection() {
        XCTAssertFalse(DuoFilePanelKeyboardHandler.shouldPassToTextResponder(action: .newFolder, inlineRenameActive: false))
    }

    func testTextEditingStillWinsForOtherActionsAndInlineRename() {
        XCTAssertTrue(DuoFilePanelKeyboardHandler.shouldPassToTextResponder(action: .deleteFile, inlineRenameActive: false))
        XCTAssertTrue(DuoFilePanelKeyboardHandler.shouldPassToTextResponder(action: .newFolder, inlineRenameActive: true))
        XCTAssertTrue(DuoFilePanelKeyboardHandler.shouldPassToTextResponder(action: nil, inlineRenameActive: false))
    }
}

// MARK: - Mounted Volume Catalog Tests

final class MountedVolumeCatalogTests: XCTestCase {
    func testMountTableSnapshotReturnsQuickly() {
        let started = Date()
        let volumes = MountedVolumeCatalog.fetch()
        XCTAssertLessThan(Date().timeIntervalSince(started), 2.0)
        XCTAssertTrue(volumes.contains { $0.url.path == "/" })
        XCTAssertTrue(volumes.allSatisfy { $0.url.isFileURL })
    }

    func testMountedVolumeIdentityDoesNotResolveFilesystemPath() {
        let url = URL(fileURLWithPath: "/Volumes/volume 3", isDirectory: true)
        let item = FinderSidebarItem(title: "volume 3", systemImage: "externaldrive", action: .navigate(url))
        let started = Date()
        XCTAssertEqual(item.identityKey, url.path)
        XCTAssertLessThan(Date().timeIntervalSince(started), 2.0)
    }

    func testCapacityUsesSnapshotBytesAndFilesystem() {
        let volume = MountedVolumeInfo(
            url: URL(fileURLWithPath: "/Volumes/volume 3", isDirectory: true),
            name: "volume 3", filesystem: "ntfs", isInternal: false,
            isRemovable: true, isLocal: true, freeBytes: 1_024, totalBytes: 2_048
        )
        let details = VolumeStatusInfo.details(for: volume)
        XCTAssertTrue(details?.label.contains("NTFS") == true)
        XCTAssertEqual(details?.usedFraction, 0.5)
        XCTAssertEqual(details?.systemImage, "externaldrive.fill")
    }
}

// MARK: - Mounted Volume Size Policy Tests

final class MountedVolumeSizePolicyTests: XCTestCase {
    func testOnlyVolumeRootIsExcludedFromRecursiveSizing() {
        XCTAssertTrue(AppState.isMountedVolumeRootPath("/Volumes/Disk"))
        XCTAssertFalse(AppState.isMountedVolumeRootPath("/Volumes/Disk/2017.01.28"))
        XCTAssertFalse(AppState.isMountedVolumeRootPath("/tmp/2017.01.28"))
    }
}
