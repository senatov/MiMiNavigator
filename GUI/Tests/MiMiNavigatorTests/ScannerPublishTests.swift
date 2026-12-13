import AppKit
import FileModelKit
import Foundation
import XCTest
@testable import MiMiNavigator

// MARK: - Scanner Publish Tests
@MainActor
final class ScannerPublishTests: XCTestCase {
    // MARK: - Preserved Metadata
    func testFreshDirectoryObjectWithSameMetadataDoesNotRepublish() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let appState = AppState()
        let scanner = appState.scanner!
        let displayed = CustomFile(path: directory.path)
        displayed.cachedDirectorySize = 4096
        displayed.sizeIsExact = true
        scanner.publishDisplayedFiles([displayed], for: .left)
        let initialVersion = appState.leftFilesVersion
        let unchanged = CustomFile(path: directory.path)
        scanner.publishDisplayedFiles([unchanged], for: .left)
        XCTAssertEqual(appState.leftFilesVersion, initialVersion)
        XCTAssertTrue(appState.displayedLeftFiles[0] === displayed)
        let changed = CustomFile(path: directory.path)
        changed.cachedChildCount = 42
        scanner.publishDisplayedFiles([changed], for: .left)
        XCTAssertEqual(appState.leftFilesVersion, initialVersion + 1)
        XCTAssertEqual(appState.displayedLeftFiles[0].cachedChildCount, 42)
        XCTAssertEqual(appState.displayedLeftFiles[0].cachedDirectorySize, 4096)
    }

    // MARK: - Unavailable Size
    func testUnavailableDirectorySizeDoesNotRepublishRepeatedPatch() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let appState = AppState()
        let scanner = appState.scanner!
        let displayed = CustomFile(path: directory.path)
        displayed.cachedDirectorySize = DirectorySizeService.unavailableSize
        scanner.publishDisplayedFiles([displayed], for: .left)
        let initialVersion = appState.leftFilesVersion
        scanner.publishDisplayedFiles([CustomFile(path: directory.path)], for: .left)
        XCTAssertEqual(appState.leftFilesVersion, initialVersion)
        XCTAssertTrue(appState.displayedLeftFiles[0] === displayed)
        let changed = CustomFile(path: directory.path)
        changed.cachedChildCount = (displayed.cachedChildCount ?? 0) + 1
        scanner.publishDisplayedFiles([changed], for: .left)
        XCTAssertEqual(appState.leftFilesVersion, initialVersion + 1)
        XCTAssertNil(appState.displayedLeftFiles[0].cachedDirectorySize)
    }

    // MARK: - Auto Fit Signature
    func testAutoFitSignatureUsesRenderedSize() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = CustomFile(path: directory.path)
        file.cachedDirectorySize = 1_000_000
        let first = ColumnAutoFitMeasurer.renderedContentSignature(columns: [.size], files: [file])
        file.cachedDirectorySize = 1_000_001
        let second = ColumnAutoFitMeasurer.renderedContentSignature(columns: [.size], files: [file])
        file.cachedDirectorySize = 2_000_000
        let third = ColumnAutoFitMeasurer.renderedContentSignature(columns: [.size], files: [file])
        XCTAssertEqual(first, second)
        XCTAssertNotEqual(second, third)
    }

    // MARK: - Column Layout Defaults
    func testFreshLayoutMatchesSavedColumnSelection() throws {
        let bundle = try XCTUnwrap(Bundle.main.url(forResource: "DefaultMimiHome", withExtension: "bundle"))
        let data = try Data(contentsOf: bundle.appendingPathComponent(".mimi/column_layout.json"))
        let bundledLayouts = try JSONDecoder().decode([String: ColumnLayoutModel].self, from: data)
        for side in [FavPanelSide.left, .right] {
            let layout = ColumnLayoutModel(panelSide: side)
            let bundled = try XCTUnwrap(bundledLayouts[side.rawValue.lowercased()])
            XCTAssertEqual(layout.configuredVisibleColumns.map(\.id), [.name, .dateModified, .size, .kind, .childCount])
            XCTAssertEqual(bundled.configuredVisibleColumns.map(\.id), layout.configuredVisibleColumns.map(\.id))
        }
    }

    // MARK: - Manual Name Width
    func testManualNameWidthReturnsWhenPanelHasSpaceAgain() {
        let layout = ColumnLayoutModel(panelSide: .left)
        layout.containerWidth = 900
        layout.nameWidth = 450
        layout.containerWidth = 530
        XCTAssertLessThan(layout.nameWidth, 450)
        XCTAssertEqual(layout.makeSnapshot().nameWidth, 450)
        layout.containerWidth = 900
        XCTAssertEqual(layout.nameWidth, 450)
    }
}

// MARK: - Panel Recovery Tests
@MainActor
final class PanelRecoveryTests: XCTestCase {
    // MARK: - Restore the Last Existing Local Visit
    func testDisconnectedHistorySkipsRemoteAndDeletedFolders() throws {
        let key = "PanelReturn.\(UUID().uuidString)"
        defer { MiMiDefaults.shared.removeObject(forKey: key) }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let deleted = root.appendingPathComponent("removed", isDirectory: true)
        try FileManager.default.createDirectory(at: deleted, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let first = try XCTUnwrap(URL(string: "sftp://other@example.test/tmp"))
        let last = try XCTUnwrap(URL(string: "sftp://test@example.test/Users"))
        let history = PanelNavigationHistory(panel: .left, storageKey: key)
        for url in [root, deleted, first, last] { history.navigateTo(url) }
        history.flush()
        let restored = PanelNavigationHistory(panel: .left, storageKey: key)
        try FileManager.default.removeItem(at: deleted)
        XCTAssertEqual(restored.currentPath, last)
        XCTAssertEqual(restored.nearestLocalDirectory(), root)
        XCTAssertEqual(restored.currentPath, root)
        restored.flush()
    }

    // MARK: - Remote Paths Do Not Require Local Counterparts
    func testRemoteTabAndParentKeepServerIdentity() throws {
        let remote = try XCTUnwrap(URL(string: "sftp://test@example.test:2222/no-local-\(UUID().uuidString)/books"))
        let tabs = TabManager(panelSide: .right, initialURL: FileManager.default.homeDirectoryForCurrentUser)
        tabs.restoreTabs(from: try JSONEncoder().encode([TabItem.directory(url: remote)]))
        XCTAssertEqual(tabs.activeTab.url, remote)
        let parent = try XCTUnwrap(DragDropTargetResolver.parentDestination(currentURL: remote))
        XCTAssertEqual(parent.host, remote.host)
        XCTAssertEqual(parent.port, 2222)
        XCTAssertEqual(parent.user, remote.user)
        XCTAssertNil(DragDropTargetResolver.parentDestination(currentURL: try XCTUnwrap(URL(string: "sftp://test@example.test"))))
    }

    // MARK: - Failure Messages
    func testListingFailuresDistinguishAccessAndConnectivity() {
        XCTAssertEqual(PanelListingFailure.classify(CocoaError(.fileReadNoPermission)), .denied)
        XCTAssertEqual(PanelListingFailure.classify(URLError(.networkConnectionLost)), .disconnected)
        XCTAssertEqual(PanelListingFailure.classify(RemoteProviderError.notConnected), .disconnected)
        XCTAssertEqual(PanelListingFailure.classify(RemoteProviderError.listingFailed), .unreadable)
    }
}

// MARK: - Directory Tree Tests
@MainActor
final class DirectoryTreeTests: XCTestCase {
    // MARK: - Disclosure and Refresh
    func testDisclosureSurvivesRefreshAndRespectsCollapse() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let child = root.appendingPathComponent("folder")
        try FileManager.default.createDirectory(at: child, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data().write(to: child.appendingPathComponent("file"))
        let file = CustomFile(path: child.path)
        let model = DirectoryTreeModel()
        let state = AppState()
        model.update([file], path: root.path, local: true, state: state)
        for _ in 0..<100 where model.rows.count == 1 { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(model.rows.map(\.depth), [0, 1])
        model.toggle(file, recursive: false, state: state)
        model.update([file], path: root.path, local: true, state: state)
        XCTAssertEqual(model.rows.count, 1)
        model.toggle(file, recursive: false, state: state)
        for _ in 0..<100 where !model.loading.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        model.update([file], path: root.path, local: true, state: state)
        XCTAssertTrue(model.expanded.contains(file.pathStr))
        model.update([], path: "/", local: true, state: state)
        XCTAssertTrue(model.rows.isEmpty)
        XCTAssertTrue(model.expanded.isEmpty)
    }

    // MARK: - Recursive Link Safety
    func testSubtreeSkipsSymlinkLoopsAndHiddenFiles() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("loop"), withDestinationURL: root)
        try Data().write(to: root.appendingPathComponent(".hidden"))
        let file = CustomFile(path: root.path)
        let result = await DirectoryTreeLoader.read([file], mode: .subtree, hidden: false)
        XCTAssertEqual(result.children.count, 1)
        XCTAssertEqual(result.children[file.pathStr]?.map(\.nameStr), ["loop"])
    }

    // MARK: - Image Representations
    func testIconSourceAndRetinaDimensions() throws {
        let icon = NSImage(size: NSSize(width: 16, height: 16))
        for pixels in [16, 32, 64] {
            let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0))
            bitmap.size = icon.size
            icon.addRepresentation(bitmap)
        }
        XCTAssertEqual(SystemIconNormalizer.sourceImage(from: icon, pixels: 32)?.width, 32)
        XCTAssertEqual(SystemIconNormalizer.sourceImage(from: icon, pixels: 48)?.width, 64)
        let folder = NSWorkspace.shared.icon(for: .folder)
        for points in [16, 20, 24] {
            let image = SystemIconNormalizer.normalize(folder, size: NSSize(width: points, height: points), displayScale: 2)
            XCTAssertEqual(image.representations.first?.pixelsWide, points * 2)
        }
    }
}

// MARK: - Device Profile Tests
@MainActor
final class DeviceProfileTests: XCTestCase {
    // MARK: - Separate Identically Named Devices
    func testRouterMergeAndSources() throws {
        let provider = NetworkNeighborhoodProvider.shared
        let saved = provider.hosts
        let observations = provider.observations
        defer { provider.hosts = saved; provider.observations = observations }
        provider.hosts = []
        provider.addResolvedHost(name: "Workstation", hostName: "192.0.2.10", port: 0, serviceType: nil, isPrinter: false)
        provider.mergeFritzHosts([
            FritzBoxHost(name: "Alpha", ip: "192.0.2.11", mac: "", isActive: true, interfaceType: "Ethernet"),
            FritzBoxHost(name: "Workstation", ip: "192.0.2.10", mac: "02:00:00:00:00:01", isActive: false, interfaceType: "Ethernet"),
            FritzBoxHost(name: "Workstation", ip: "192.0.2.12", mac: "", isActive: false, interfaceType: "Ethernet")
        ])
        XCTAssertEqual(provider.hosts.count, 3)
        let host = try XCTUnwrap(provider.hosts.first { $0.hostName == "192.0.2.10" })
        XCTAssertEqual(host.rawMAC, "02:00:00:00:00:01")
        let profile = provider.profile(for: host)
        XCTAssertEqual(profile.status, "Online")
        XCTAssertTrue(profile.text.contains("FRITZ!Box"))
        XCTAssertTrue(profile.text.contains("Bonjour"))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        XCTAssertEqual(try decoder.decode(NetworkDeviceProfile.self, from: profile.json()).name, profile.name)
    }

    // MARK: - No Credentials in Connection History
    func testVisitExcludesCredentials() throws {
        let url = try XCTUnwrap(URL(string: "sftp://sample:secret@example.invalid/folder?token=hidden"))
        let visit = try XCTUnwrap(NetworkVisit(url))
        XCTAssertEqual(visit.path, "/folder")
        XCTAssertEqual(visit.host, "example.invalid")
        let data = String(decoding: try JSONEncoder().encode(visit), as: UTF8.self)
        for value in ["sample", "secret", "token", "hidden"] { XCTAssertFalse(data.contains(value)) }
    }

    // MARK: - Local XML Inventory
    func testInventoryRequiresMatchingIdentity() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let xml = """
        <nmaprun><host><address addrtype="ipv4" addr="192.0.2.15"/>
        <address addrtype="mac" addr="02:00:00:00:00:01" vendor="Example"/></host></nmaprun>
        """
        try Data(xml.utf8).write(to: url)
        let match = try await DeviceInventory.read(url, address: "192.0.2.15", mac: nil)
        XCTAssertEqual(match?.fields["Manufacturer"], "Example")
        let mismatch = try await DeviceInventory.read(url, address: "192.0.2.15", mac: "02:00:00:00:00:02")
        XCTAssertNil(mismatch)
    }
}
