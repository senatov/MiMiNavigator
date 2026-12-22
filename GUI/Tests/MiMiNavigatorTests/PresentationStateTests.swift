import AppKit
import FileModelKit
import Foundation
import FindFilesKit
import XCTest

@testable import MiMiNavigator

// MARK: - Remote Server URL Parser Tests
@MainActor
final class RemoteServerURLParserTests: XCTestCase {
    // MARK: - Incomplete Scheme Input
    func testIncompleteSchemeInputDoesNotParseOrCrash() {
        for input in ["sftp:", "sftp:/", "sftp://"] {
            XCTAssertNil(RemoteServerURLParser.parse(input))
        }
    }
    // MARK: - Complete SFTP URL
    func testCompleteSFTPURLParsesAllTypedFields() {
        let parsed = RemoteServerURLParser.parse("sftp://senatov@192.168.178.59")
        XCTAssertEqual(parsed?.proto, .sftp)
        XCTAssertEqual(parsed?.host, "192.168.178.59")
        XCTAssertEqual(parsed?.user, "senatov")
        XCTAssertNil(parsed?.port)
    }
    // MARK: - Name Field Change Classification
    func testFullURLPasteTriggersAutoParse() {
        XCTAssertTrue(
            RemoteServerURLParser.shouldAutoParseNameChange(
                from: "",
                to: "sftp://senatov@192.168.178.59"
            )
        )
    }
    func testCharacterByCharacterURLEntryDoesNotAutoParse() {
        let value = "sftp://senatov@192.168.178.59"
        var previous = ""
        for character in value {
            let next = previous + String(character)
            XCTAssertFalse(RemoteServerURLParser.shouldAutoParseNameChange(from: previous, to: next))
            previous = next
        }
    }
    // MARK: - Development Update Protection
    func testDerivedDataBundleIsProtectedFromReleaseReplacement() {
        let url = URL(fileURLWithPath: "/Users/test/Library/Developer/Xcode/DerivedData/App/Build/Products/Debug/MiMiNavigator.app")
        XCTAssertTrue(UpdateChecker.isDevelopmentBundle(url))
        XCTAssertFalse(UpdateChecker.isDevelopmentBundle(URL(fileURLWithPath: "/Applications/MiMiNavigator.app")))
    }
    // MARK: - Update Minimum System Version
    func testUpdateRejectsAnUnsupportedSystemBeforeReplacement() {
        let minimum = UpdateSystemCompatibility.parse("27.0")
        XCTAssertNotNil(minimum)
        XCTAssertNil(UpdateSystemCompatibility.parse("27.beta"))
        XCTAssertNil(UpdateSystemCompatibility.parse(""))
        guard let minimum else { return }
        XCTAssertFalse(UpdateSystemCompatibility.supports(current: OperatingSystemVersion(majorVersion: 26, minorVersion: 9, patchVersion: 0), minimum: minimum))
        XCTAssertTrue(UpdateSystemCompatibility.supports(current: OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 0), minimum: minimum))
        XCTAssertTrue(UpdateSystemCompatibility.supports(current: OperatingSystemVersion(majorVersion: 27, minorVersion: 1, patchVersion: 0), minimum: minimum))
    }
    // MARK: - Corrected Release Version
    func testCorrectedVersionReplacesLegacyAndMistypedRelease() {
        XCTAssertTrue(UpdateChecker.isNewer("0.9.1", than: "0.9.9.8.7"))
        XCTAssertTrue(UpdateChecker.isNewer("0.9.1.2", than: "0.9.9.8.7"))
        XCTAssertTrue(UpdateChecker.isNewer("0.9.1.2", than: "0.9.1"))
        XCTAssertTrue(UpdateChecker.isNewer("0.9.2.0", than: "0.9.1.9"))
        XCTAssertTrue(UpdateChecker.isNewer("0.9.1", than: "9.9.1"))
        XCTAssertFalse(UpdateChecker.isNewer("0.9.9.8.7", than: "0.9.1"))
        XCTAssertFalse(UpdateChecker.isNewer("0.9.9.8.7", than: "0.9.1.2"))
        XCTAssertFalse(UpdateChecker.isNewer("0.9.1.9", than: "0.9.2.0"))
        XCTAssertTrue(UpdateChecker.isNewer("0.9.2", than: "0.9.1"))
        XCTAssertFalse(UpdateChecker.isNewer("0.9.1", than: "0.9.2"))
    }
    // MARK: - Refresh Stale Update Offers
    func testUpdateSkipsIntermediateVersionsAndOlderRebuilds() {
        func image(_ id: Int) -> GitHubAsset {
            GitHubAsset(id: id, name: "MiMiNavigator.dmg", browserDownloadURL: "https://example.org/\(id).dmg",
                        size: 100, digest: nil, createdAt: nil, updatedAt: "2026-12-17T10:0\(id):00Z")
        }
        func release(_ version: String, _ ids: [Int]) -> GitHubRelease {
            GitHubRelease(tagName: "v" + version, name: "", body: "", htmlURL: "", publishedAt: "", assets: ids.map(image))
        }
        let offer = release("0.9.2.1", [1])
        let newest = release("0.9.3.0", [1, 3, 2])
        XCTAssertTrue(UpdateChecker.canReplaceOffer(offer, with: newest))
        XCTAssertEqual(newest.installableDMG?.id, 3)
        XCTAssertFalse(UpdateChecker.canReplaceOffer(newest, with: offer))
        XCTAssertTrue(UpdateChecker.canReplaceOffer(release("0.9.3.0", [1]), with: newest))
        XCTAssertFalse(UpdateChecker.canReplaceOffer(newest, with: release("0.9.3.0", [2])))
        XCTAssertFalse(UpdateChecker.canReplaceOffer(offer, with: release("0.9.4.0", [])))
    }
    // MARK: - Resource Chart Scale
    func testResourceChartScaleKeepsHeadroomWithoutExaggeratingThreadChanges() {
        let samples = [MemoryGraphSample(footprint: 101, compressed: 0), MemoryGraphSample(footprint: 108, compressed: 8)]
        XCTAssertEqual(ResourceChartScale.memoryCeiling(samples), 128)
        XCTAssertEqual(ResourceChartScale.memoryCeiling([]), 32)
        let bounds = ResourceChartScale.threadBounds([10, 11])
        XCTAssertEqual(bounds, 7...14)
        let first = ResourceChartScale.point(index: 0, count: 2, value: 10, bounds: bounds, size: CGSize(width: 62, height: 22))
        let last = ResourceChartScale.point(index: 1, count: 2, value: 11, bounds: bounds, size: CGSize(width: 62, height: 22))
        XCTAssertLessThan(first.x, last.x)
        XCTAssertLessThan(last.y, first.y)
        XCTAssertLessThan(first.y - last.y, 4)
    }
}

// MARK: - Presentation State Tests
@MainActor
final class PresentationStateTests: XCTestCase {
    // MARK: - Window Policy
    func testStandaloneWindowPolicyUsesNormalNonFloatingPanel() {
        let panel = NSPanel()
        WindowPresentationPolicy.apply(.standalone, to: panel)
        XCTAssertFalse(panel.isFloatingPanel)
        XCTAssertFalse(panel.hidesOnDeactivate)
        XCTAssertEqual(panel.level, .normal)
        XCTAssertTrue(WindowPresentationPolicy.isStandalone(panel))
    }
    func testModalDecisionPolicyHidesOutsideActiveApplication() {
        let panel = NSPanel()
        WindowPresentationPolicy.apply(.modalDecision, to: panel)
        XCTAssertTrue(panel.isFloatingPanel)
        XCTAssertTrue(panel.hidesOnDeactivate)
        XCTAssertEqual(panel.level, .modalPanel)
        XCTAssertFalse(WindowPresentationPolicy.isStandalone(panel))
    }
    // MARK: - Find Files Criteria
    func testRepeatedSearchConfigurationUsesNewPanelDirectory() {
        let viewModel = FindFilesViewModel()
        viewModel.searchDirectory = "/old/location"
        viewModel.advancedSettings.searchDirectory = "/old/advanced"
        viewModel.configure(searchPath: "/new/location")
        XCTAssertEqual(viewModel.searchDirectory, "/new/location")
        XCTAssertEqual(viewModel.advancedSettings.searchDirectory, "/new/location")
    }
    // MARK: - Window Replacement
    func testReplacementReleasesHiddenWindowContentAndDelegate() {
        let panel = NSPanel()
        panel.isReleasedWhenClosed = false
        let delegate = ReplacementTestDelegate()
        panel.delegate = delegate
        panel.contentView = NSView()
        panel.orderOut(nil)
        WindowReplacement.close(panel)
        XCTAssertNil(panel.contentView)
        XCTAssertNil(panel.delegate)
        XCTAssertFalse(panel.isVisible)
        XCTAssertFalse(delegate.didClose)
    }
    func testContentSearchNormalizesFolderOnlyFilter() {
        let viewModel = FindFilesViewModel()
        viewModel.activeModule = .advanced
        viewModel.advancedSettings.searchText = "invoice"
        viewModel.advancedSettings.itemTypeFilter = .foldersOnly
        viewModel.advancedSettings.emptyFoldersOnly = true
        viewModel.normalizeContentSearchSettings()
        XCTAssertEqual(viewModel.advancedSettings.itemTypeFilter, .filesOnly)
        XCTAssertFalse(viewModel.advancedSettings.emptyFoldersOnly)
    }

    func testResetAdvancedFiltersPreservesPrimaryCriteria() {
        let viewModel = FindFilesViewModel()
        viewModel.advancedSettings.fileNamePattern = "*.pdf"
        viewModel.advancedSettings.searchText = "invoice"
        viewModel.advancedSettings.searchDirectory = "/tmp"
        viewModel.advancedSettings.itemTypeFilter = .filesOnly
        viewModel.advancedSettings.useSizeFilter = true
        viewModel.advancedSettings.useStaleItemFilter = true
        viewModel.resetAdvancedFilters()
        XCTAssertEqual(viewModel.advancedSettings.fileNamePattern, "*.pdf")
        XCTAssertEqual(viewModel.advancedSettings.searchText, "invoice")
        XCTAssertEqual(viewModel.advancedSettings.searchDirectory, "/tmp")
        XCTAssertEqual(viewModel.advancedSettings.itemTypeFilter, .filesAndFolders)
        XCTAssertFalse(viewModel.advancedSettings.useSizeFilter)
        XCTAssertFalse(viewModel.advancedSettings.useStaleItemFilter)
    }
    // MARK: - Media Conversion Phase
    func testMediaConversionActivePhases() {
        XCTAssertTrue(MediaConversionPhase.preparing.isActive)
        XCTAssertTrue(MediaConversionPhase.running(tool: "ffmpeg").isActive)
        XCTAssertTrue(MediaConversionPhase.awaitingDecision(reason: "size").isActive)
        XCTAssertFalse(MediaConversionPhase.cancelled.isActive)
        XCTAssertFalse(MediaConversionPhase.completed(output: URL(fileURLWithPath: "/tmp/out.gif")).isActive)
    }
    // MARK: - File Operation Notices

    func testFileOperationNoticeDurationsAreOneAndAHalfTimesShorter() {
        XCTAssertEqual(FileOperationOutcomePresenter.toastDisplayDuration, .milliseconds(1_600))
        XCTAssertEqual(FileOperationOutcomePresenter.bannerDisplayDuration, .milliseconds(5_333))
    }
}

// MARK: - Replacement Test Delegate
@MainActor
private final class ReplacementTestDelegate: NSObject, NSWindowDelegate {
    var didClose = false
    func windowWillClose(_ notification: Notification) {
        didClose = true
    }
}

// MARK: - Editable Search Template Tests
@MainActor
final class FindFilesTemplateTests: XCTestCase {
    // MARK: - Shared Directory Scope
    func testSearchDirectoryIsSharedByBothModules() {
        let viewModel = FindFilesViewModel()
        viewModel.searchDirectory = "/tmp"
        viewModel.activeModule = .general
        XCTAssertEqual(viewModel.activeSearchSettings.searchDirectory, "/tmp")
        viewModel.activeModule = .advanced
        XCTAssertEqual(viewModel.activeSearchSettings.searchDirectory, "/tmp")
        viewModel.selectAdvancedEditor(templates: true)
        XCTAssertEqual(viewModel.searchDirectory, "/tmp")
        viewModel.searchDirectory = "/Users"
        viewModel.selectAdvancedEditor(templates: false)
        XCTAssertEqual(viewModel.searchDirectory, "/Users")
    }
    // MARK: - Reject File Targets
    func testSearchRejectsFileAsDirectory() {
        let viewModel = FindFilesViewModel()
        viewModel.activeModule = .general
        viewModel.searchDirectory = #filePath
        viewModel.startSearch()
        XCTAssertNotNil(viewModel.errorMessage)
        XCTAssertNotEqual(viewModel.searchState, .searching)
        viewModel.configure(searchPath: #filePath)
        XCTAssertEqual(viewModel.searchDirectory, URL(fileURLWithPath: #filePath).deletingLastPathComponent().path)
    }
    // MARK: - Mutually Exclusive Editors
    func testEditorSwitchRestoresIndependentCriteria() {
        let viewModel = FindFilesViewModel()
        viewModel.activeModule = .advanced
        viewModel.advancedSettings = FindFilesSearchSettings()
        viewModel.advancedSettings.fileNamePattern = "*.swift"
        viewModel.advancedSettings.searchDirectory = "/tmp/manual"
        viewModel.selectAdvancedEditor(templates: true)
        XCTAssertTrue(viewModel.usesTemplateEditor)
        XCTAssertEqual(viewModel.activeSearchSettings.activePreset, .largeStaleFiles)
        viewModel.advancedSettings.staleAgeAmount = "3"
        viewModel.selectAdvancedEditor(templates: false)
        XCTAssertFalse(viewModel.usesTemplateEditor)
        XCTAssertEqual(viewModel.activeSearchSettings.fileNamePattern, "*.swift")
        XCTAssertEqual(viewModel.activeSearchSettings.searchDirectory, "/tmp/manual")
        XCTAssertFalse(viewModel.activeSearchSettings.useStaleItemFilter)
        viewModel.selectAdvancedEditor(templates: true)
        XCTAssertEqual(viewModel.activeSearchSettings.staleAgeAmount, "3")
    }
    // MARK: - Content Fitting
    func testResultAutofitKeepsSizeCompactAndUsesAvailableWidth() {
        let table = NSTableView(frame: NSRect(x: 0, y: 0, width: 1000, height: 300))
        for title in ["Name", "Location", "Size"] {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(title))
            column.title = title
            column.minWidth = 40
            column.maxWidth = 1000
            table.addTableColumn(column)
        }
        FindFilesResultsColumnFit.apply(to: table, widths: ["Name": 300, "Location": 400, "Size": 80])
        XCTAssertEqual(table.tableColumns[2].width, 80, accuracy: 1)
        XCTAssertGreaterThan(table.tableColumns[1].width, table.tableColumns[0].width)
        XCTAssertLessThanOrEqual(table.tableColumns.reduce(0) { $0 + $1.width }, 1000)
    }

    func testResultAutofitUsesColumnTitlesAfterReordering() {
        let table = NSTableView(frame: NSRect(x: 0, y: 0, width: 800, height: 300))
        for title in ["#", "Name", "Location", "Size"] {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(title))
            column.title = title
            column.minWidth = 30
            column.maxWidth = 800
            table.addTableColumn(column)
        }
        table.moveColumn(3, toColumn: 1)
        FindFilesResultsColumnFit.apply(to: table, widths: ["#": 36, "Name": 300, "Location": 400, "Size": 80])
        XCTAssertEqual(table.tableColumns.map(\.title), ["#", "Size", "Name", "Location"])
        XCTAssertEqual(table.tableColumns[0].width, 36, accuracy: 1)
        XCTAssertEqual(table.tableColumns[1].width, 80, accuracy: 1)
        XCTAssertGreaterThan(table.tableColumns[3].width, table.tableColumns[2].width)
    }
    // MARK: - Independent Leftover Criterion
    func testDisabledLeftoverCriterionSurvivesPersistence() throws {
        let viewModel = FindFilesViewModel()
        viewModel.applyApplicationLeftoversPreset()
        viewModel.advancedSettings.usesApplicationLeftovers = false
        let data = try JSONEncoder().encode(viewModel.advancedSettings)
        let restored = try JSONDecoder().decode(FindFilesSearchSettings.self, from: data)
        XCTAssertEqual(restored.activePreset, .applicationLeftovers)
        XCTAssertFalse(restored.usesApplicationLeftovers)
    }
    // MARK: - Legacy Preferences
    func testLegacyLeftoverPresetRetainsSpecializedSearch() throws {
        var settings = FindFilesSearchSettings()
        settings.activePreset = .applicationLeftovers
        let data = try JSONEncoder().encode(settings)
        let restored = try JSONDecoder().decode(FindFilesSearchSettings.self, from: data)
        XCTAssertTrue(restored.usesApplicationLeftovers)
    }
    // MARK: - Editable Directory
    func testDirectoryEditDisablesHiddenLibraryScopeAndPreservesTemplate() {
        let viewModel = FindFilesViewModel()
        viewModel.applyApplicationLeftoversPreset()
        viewModel.advancedSettings.searchDirectory = "/tmp"
        viewModel.markAdvancedCriteriaEdited()
        XCTAssertFalse(viewModel.advancedSettings.usesApplicationLeftovers)
        XCTAssertEqual(viewModel.advancedSettings.activePreset, .applicationLeftovers)
    }
    // MARK: - Disabled Age Criterion
    func testDisabledAgeDoesNotValidateOrApplyStaleValues() {
        let viewModel = FindFilesViewModel()
        viewModel.activeModule = .advanced
        viewModel.applyLargeStaleFilesPreset()
        viewModel.advancedSettings.useStaleItemFilter = false
        viewModel.advancedSettings.staleAgeAmount = "invalid"
        viewModel.errorMessage = nil
        XCTAssertNil(viewModel.staleAgeDaysIfNeeded())
        XCTAssertNil(viewModel.errorMessage)
        var criteria = FindFilesCriteria(searchDirectory: URL(fileURLWithPath: "/tmp"))
        viewModel.applyStaleCriteria(to: &criteria, settings: viewModel.advancedSettings, staleAgeDays: 365)
        XCTAssertNil(criteria.modificationOlderThanDays)
        XCTAssertNil(criteria.accessOlderThanDays)
    }
    // MARK: - Template Transitions
    func testNewTemplatesClearConflictingCriteria() {
        let viewModel = FindFilesViewModel()
        viewModel.searchDirectory = "/Users"
        viewModel.applyApplicationLeftoversPreset()
        viewModel.advancedSettings.invertFileNamePattern = true
        viewModel.applyRecentlyModifiedPreset()
        XCTAssertFalse(viewModel.advancedSettings.usesApplicationLeftovers)
        XCTAssertFalse(viewModel.advancedSettings.invertFileNamePattern)
        XCTAssertFalse(viewModel.advancedSettings.useStaleItemFilter)
        XCTAssertFalse(viewModel.advancedSettings.useSizeFilter)
        XCTAssertTrue(viewModel.advancedSettings.useDateFilter)
        XCTAssertEqual(Calendar.current.dateComponents([.day], from: viewModel.advancedSettings.dateFrom, to: viewModel.advancedSettings.dateTo).day, 7)
        viewModel.applyOldDownloadsPreset()
        XCTAssertFalse(viewModel.advancedSettings.useDateFilter)
        XCTAssertTrue(viewModel.advancedSettings.useStaleItemFilter)
        XCTAssertEqual(viewModel.advancedSettings.staleAgeAmount, "6")
        XCTAssertEqual(viewModel.advancedSettings.searchDirectory, "/Users")
    }
}

// MARK: - Archive artwork
@MainActor
final class ArchiveArtworkTests: XCTestCase {
    // MARK: - Check actual bundle resources, including encrypted archives
    func testEveryArchiveFamilyHasArtwork() throws {
        var names = Set(ArchiveExtensions.all.map {
            SmartIconService.archiveIconAssetName(for: $0, isEncrypted: false)
        })
        names.insert(SmartIconService.archiveIconAssetName(for: "zip", isEncrypted: true))
        for name in names {
            let image = try XCTUnwrap(NSImage(named: name), name)
            XCTAssertTrue(image.isValid, name)
        }
    }
    // MARK: - Distinct formats remain visible without installed archive applications
    func testArchiveFormatsHaveDistinctRowArtwork() throws {
        let size = NSSize(width: 18, height: 18)
        let formats = ["zip", "rar", "7z", "tar", "gz", "xz", "lzo", "arj"]
        let icons = try formats.map { ext in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + ext)
            return try XCTUnwrap(SmartIconService.icon(for: url, size: size).tiffRepresentation)
        }
        XCTAssertEqual(Set(icons).count, formats.count)
    }
    // MARK: - Test generic fallback for rare, unregistered extensions
    func testRareExtensionsUseDistinctFallbacksWithoutMutatingBase() throws {
        let base = NSWorkspace.shared.icon(for: .data)
        let originalSize = base.size
        let first = FileFormatArtwork.labelled(base, extension: "mimixyz")
        let second = FileFormatArtwork.labelled(base, extension: "mimiabc")
        let size = NSSize(width: 48, height: 48)
        XCTAssertNotEqual(SystemIconNormalizer.normalize(first, size: size).tiffRepresentation,
                          SystemIconNormalizer.normalize(second, size: size).tiffRepresentation)
        XCTAssertEqual(base.size, originalSize)
    }
    // MARK: - Exercise the file row and preview with and without a local file
    func testDiskImageRendersBundledArtwork() throws {
        let artwork = try XCTUnwrap(NSImage(named: "DiskImageInstaller"))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".DMG")
        let size = NSSize(width: 18, height: 18)
        SmartIconService.clearMemoryCache()
        defer {
            SmartIconService.clearMemoryCache()
            try? FileManager.default.removeItem(at: url)
        }
        let expected = SystemIconNormalizer.normalize(artwork, size: size)
        XCTAssertEqual(SmartIconService.icon(for: url, size: size).tiffRepresentation, expected.tiffRepresentation)
        try Data().write(to: url)
        let file = CustomFile(path: url.path)
        for scale in [CGFloat(1), CGFloat(2)] {
            let row = SmartIconService.icon(for: file, size: size.width, displayScale: scale)
            let reference = SystemIconNormalizer.normalize(artwork, size: size, displayScale: scale)
            XCTAssertEqual(row.tiffRepresentation, reference.tiffRepresentation)
        }
        XCTAssertEqual(SmartIconService.icon(for: url, size: size).tiffRepresentation, expected.tiffRepresentation)
    }
}
