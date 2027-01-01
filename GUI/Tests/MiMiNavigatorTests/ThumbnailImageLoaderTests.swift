import AppKit
import FileModelKit
import SwiftUI
import Synchronization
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
    // MARK: - Quick actions
    func testQuickActionSymbolsKeepTheirOwnArtwork() {
        for name in ["scissors", "doc.on.doc", "clipboard", "pencil", "square.and.arrow.up", "trash", "wrench", "arrowshape.turn.up.right"] {
            XCTAssertNotNil(NSImage(systemSymbolName: name, accessibilityDescription: nil), name)
            let quick = ContextMenuIcon.image(name, quick: true)
            XCTAssertFalse(quick.isTemplate)
            XCTAssertFalse(quick === ContextMenuIcon.image(name))
        }
    }
    // MARK: - Color separation in both appearances
    func testActionColorsSurviveDrawing() throws {
        let previous = NSAppearance.currentDrawing()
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
            // Regression guard: the scoped appearance must not leak into the process.
            // (No manual restore here — the deprecated setters persist to global prefs.)
            XCTAssertEqual(NSAppearance.currentDrawing(), previous,
                           "performAsCurrentDrawingAppearance leaked \(mode) into the process")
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
            MultiSelectionContextMenu(markedCount: 2, panelSide: .left) { _ in }
            FileContextMenu(file: CustomFile(path: #filePath), panelSide: .left) { _ in }.fileOperationsSection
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
        for title in ["Close Tab", "Duplicate Tab", "Open Location", "Attributes…", "Selection"] {
            XCTAssertEqual(menu.item(withTitle: title)?.image?.isTemplate, false, title)
        }
        let selection = try XCTUnwrap(menu.item(withTitle: "Selection")?.submenu)
        XCTAssertEqual(selection.item(at: 0)?.image?.isTemplate, false)
        for title in ["Cut", "Copy", "Duplicate", "Make Alias", "Move to Trash"] {
            XCTAssertEqual(menu.item(withTitle: title)?.image?.isTemplate, false, title)
        }
        menu.performActionForItem(at: try XCTUnwrap(menu.items.firstIndex { $0.title == "Duplicate Tab" }))
        XCTAssertTrue(duplicated)
    }
}
// MARK: - Panel resource lifetime
@MainActor
final class PanelResourceLifetimeTests: XCTestCase {
    // MARK: - Supersede a blocked GPS scan during repeated panel refreshes
    @MainActor
    func testGeoTagScanCancellation() async throws {
        let started = Mutex(0), release = DispatchSemaphore(value: 0)
        let scans = PanelGeoTagScans { _ in
            started.withLock { $0 += 1 }
            _ = release.wait(timeout: .now() + 3)
            return true
        }
        let url = URL(fileURLWithPath: #filePath)
        let file = PanelGeoTagScans.Candidate(path: url.path, url: url, modified: nil)
        for _ in 0..<12 {
            scans.replace([file, file], side: .left, directory: "old") { _ in XCTFail("Stale GPS result") }
        }
        for _ in 0..<200 where started.withLock({ $0 == 0 }) { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(started.withLock { $0 }, 1)
        var result: Set<String> = []
        scans.replace([file], side: .right, directory: "new") { result = $0 }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(started.withLock { $0 }, 1)
        scans.replace([], side: .left, directory: "empty") { _ in XCTFail("Empty scan") }
        release.signal()
        release.signal()
        for _ in 0..<200 where result.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(result, [url.path])
    }
    // MARK: - Non-owning scroll references
    func testScrollReferencesDoNotKeepDetachedViewAlive() {
        var reference = PanelScrollReference()
        var overlay = DragOverlayView(panelSide: .left, scrollView: nil, rows: { [] })
        autoreleasepool {
            let scroll = NSScrollView()
            reference.view = scroll
            overlay.scrollView = scroll
            XCTAssertTrue(reference.view === scroll)
            XCTAssertTrue(overlay.scrollView === scroll)
        }
        XCTAssertNil(reference.view)
        XCTAssertNil(overlay.scrollView)
    }
    // MARK: - Detached drag snapshot
    func testDismantledOverlayReleasesDirectorySnapshot() {
        let view = DragNSView(appState: AppState())
        weak var retained: CustomFile?
        autoreleasepool {
            let file = CustomFile(path: "/tmp")
            retained = file
            view.currentRows = { [file] in [file] }
            view.onMouseDownFile = { [file] _, _ in _ = file.nameStr }
        }
        XCTAssertNotNil(retained)
        DragOverlayView.dismantleNSView(view, coordinator: ())
        XCTAssertNil(retained)
        XCTAssertTrue(view.currentRows().isEmpty)
    }
    // MARK: - Pipe teardown
    func testFinalReadClosesPipeAndIgnoresQueuedReads() throws {
        let pipe = Pipe()
        let output = MediaProcessOutput()
        try pipe.fileHandleForWriting.write(contentsOf: Data("last".utf8))
        try pipe.fileHandleForWriting.close()
        let reader = pipe.fileHandleForReading
        let descriptor = reader.fileDescriptor
        let text = output.read(reader, toEnd: true)
        let result = fcntl(descriptor, F_GETFD)
        let failure = errno
        XCTAssertEqual(text, "last")
        XCTAssertEqual(result, -1)
        XCTAssertEqual(failure, EBADF)
        XCTAssertEqual(output.read(reader), "")
        XCTAssertEqual(output.snapshot().bytes, 4)
    }
    // MARK: - Process completion and failure
    func testConversionProcessReleasesActiveTask() async throws {
        let service = MediaConversionService.shared
        let panel = ProgressPanel.shared
        for _ in 0..<10 {
            let text = try await service.runProcess(executablePath: "/bin/echo", arguments: ["ok"], panel: panel)
            XCTAssertEqual(text, "ok\n")
            XCTAssertNil(service.activeProcess)
        }
        do {
            _ = try await service.runProcess(executablePath: "/missing-\(UUID())", arguments: [], panel: panel)
            XCTFail("Missing executable unexpectedly launched")
        } catch {
            XCTAssertNil(service.activeProcess)
        }
    }
}
// MARK: - Thumbnail menu lifetime
extension PanelResourceLifetimeTests {
    // MARK: - Menu must not retain unrelated directory entries
    func testThumbnailMenuReleasesOffscreenFiles() async throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 220), styleMask: .titled, backing: .buffered, defer: false)
        defer { window.orderOut(nil) }
        let state = AppState()
        var files = (0..<140).map { CustomFile(path: "/tmp/thumbnail-lifetime-\($0)") }
        weak var offscreen: CustomFile?
        offscreen = files.last
        let host = NSHostingView(rootView: AnyView(ThumbnailGridView(
            files: files, selectedID: nil, panelSide: .left, cellSize: 88,
            onSelect: { _ in }, onDoubleClick: { _ in }
        ).environment(state).environment(DragDropManager.shared)))
        files.removeAll()
        window.contentView = host
        window.orderFront(nil)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(150))
        let event = try XCTUnwrap(NSEvent.mouseEvent(with: .rightMouseDown, location: NSPoint(x: 58, y: 165), modifierFlags: [],
            timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
        let menu = try XCTUnwrap(host.hitTest(event.locationInWindow)?.menu(for: event) ?? host.menu(for: event))
        XCTAssertGreaterThan(menu.numberOfItems, 0)
        XCTAssertNotNil(offscreen)
        host.rootView = AnyView(Color.clear)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(300))
        withExtendedLifetime(menu) { XCTAssertNil(offscreen) }
    }
}
// MARK: - Live table refresh
extension PanelResourceLifetimeTests {
    // MARK: - Native scrolling survives directory edits
    func testTableRefreshKeepsScrollViewAndUpdatesRows() async throws {
        let state = AppState()
        let files = (0..<60).map { CustomFile(path: "/tmp/resource-test-\($0)") }
        let tab = TabItem.directory(url: FileManager.default.homeDirectoryForCurrentUser, viewMode: .list)
        state.tabManager(for: .left).restoreTabs(from: try JSONEncoder().encode([tab]))
        state.displayedLeftFiles = files
        let root = FilePanelView(selectedSide: .left, containerWidth: 1200, leftPanelWidth: .constant(600), appState: state)
            .environment(state).environment(DragDropManager.shared)
        let host = NSHostingView(rootView: root)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: .titled, backing: .buffered, defer: false)
        window.contentView = host
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(300))
        let overlay = try XCTUnwrap(DragDropManager.shared.dragOverlays.allObjects.first { $0.window === window && $0.fileScrollView != nil })
        let scroll = try XCTUnwrap(overlay.fileScrollView)
        XCTAssertTrue(overlay.currentRows().contains { $0.id == files[0].id })
        state.displayedLeftFiles = Array(files.dropFirst())
        window.setContentSize(NSSize(width: 620, height: 430))
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertTrue(overlay.fileScrollView === scroll)
        XCTAssertFalse(overlay.currentRows().contains { $0.id == files[0].id })
        XCTAssertTrue(overlay.currentRows().contains { $0.id == files[1].id })
    }
}
// MARK: - New tab tests
@MainActor
final class NewTabTests: XCTestCase {
    // MARK: - Home and list override the previous tab
    func testBlankTabDefaultsOnBothSides() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let current = URL(fileURLWithPath: "/Users", isDirectory: true)
        for side in [FavPanelSide.left, .right] {
            let manager = TabManager(panelSide: side, initialURL: current)
            let original = TabItem.directory(url: current, viewMode: .thumbnail)
            manager.restoreTabs(from: try JSONEncoder().encode([original]))
            let tab = try XCTUnwrap(manager.addBlankTab(currentFolder: current, preferences: NewTabPreferences(defaults: defaults)))
            XCTAssertEqual(tab.url, FileManager.default.homeDirectoryForCurrentUser)
            XCTAssertEqual(tab.viewMode, .list)
            XCTAssertFalse(manager.activeTabNeedsDirectoryMode)
            XCTAssertEqual(manager.tabs.first?.viewMode, .thumbnail)
        }
    }
    // MARK: - Explicit destinations retain their own behavior
    func testConfiguredAndExplicitTabs() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: NewTabPreferences.currentFolderKey)
        let current = URL(fileURLWithPath: "/Users", isDirectory: true)
        let manager = TabManager(panelSide: .left, initialURL: current)
        for mode in PanelViewMode.allCases {
            defaults.set(mode.rawValue, forKey: NewTabPreferences.viewModeKey)
            let tab = try XCTUnwrap(manager.addBlankTab(currentFolder: current, preferences: NewTabPreferences(defaults: defaults)))
            XCTAssertEqual(tab.url, current)
            XCTAssertEqual(tab.viewMode, mode)
            XCTAssertFalse(manager.activeTabNeedsDirectoryMode)
            manager.closeActiveTab()
        }
        let target = FileManager.default.homeDirectoryForCurrentUser
        XCTAssertEqual(manager.addTab(url: target)?.url, target)
        XCTAssertTrue(manager.activeTabNeedsDirectoryMode)
    }
    // MARK: - Capacity failures must not reuse the active tab
    func testFullPanelRejectsAllNewTabs() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let manager = TabManager(panelSide: .left, initialURL: home)
        for _ in 0..<64 where manager.canAddTab {
            manager.addTab(url: home)
        }
        let ids = manager.tabs.map(\.id)
        let active = manager.activeTabID
        XCTAssertFalse(manager.canAddTab)
        XCTAssertNil(manager.addBlankTab(currentFolder: home))
        XCTAssertNil(manager.addTab(url: home.deletingLastPathComponent()))
        XCTAssertNil(manager.addTab(url: home, archiveURL: home.appendingPathComponent("test.zip")))
        XCTAssertNil(manager.duplicateTab(active))
        XCTAssertEqual(manager.tabs.map(\.id), ids)
        XCTAssertEqual(manager.activeTabID, active)
        XCTAssertNil(manager.activeTab.archiveURL)
    }
    // MARK: - Start menu navigation
    func testStartMenuFollowsActiveTab() async throws {
        let previous = AppStateProvider.shared
        defer { AppStateProvider.shared = previous }
        let state = AppState()
        AppStateProvider.shared = state
        state.focusedPanel = .left
        let manager = state.tabManager(for: .left)
        let first = URL(fileURLWithPath: "/Users", isDirectory: true)
        let second = FileManager.default.homeDirectoryForCurrentUser
        let tabs = [first, second].map { TabItem.directory(url: $0, viewMode: .list) }
        manager.restoreTabs(from: try JSONEncoder().encode(tabs))
        manager.selectTab(tabs[0].id)
        for (command, destination) in [("Next Tab", second), ("Previous Tab", first), ("Close Tab", second)] {
            let item = try XCTUnwrap(startMenuCategory.items.first { $0.title == command })
            item.action()
            try await Task.sleep(for: .milliseconds(300))
            XCTAssertEqual(manager.activeTab.url.path, destination.path)
            XCTAssertEqual(state.url(for: .left).path, destination.path)
        }
    }
    // MARK: - Settings persistence
    func testNewTabPickersInSettings() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let host = NSHostingView(rootView: NewTabSettingsGroup().defaultAppStorage(defaults).frame(width: 720))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 110), styleMask: .titled, backing: .buffered, defer: false)
        window.contentView = host
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(150))
        // Rightmost segments in the folder and view rows.
        try click(window, at: NSPoint(x: 420, y: 68))
        try click(window, at: NSPoint(x: 470, y: 33))
        try await Task.sleep(for: .milliseconds(100))
        let preferences = NewTabPreferences(defaults: defaults)
        XCTAssertTrue(preferences.useCurrentFolder)
        XCTAssertEqual(preferences.viewMode, .tree)
    }
    // MARK: - Tab bar action
    func testPlusButtonOpensConfiguredTabOnItsOwnPanel() async throws {
        let state = AppState()
        let manager = state.tabManager(for: .right)
        let previous = manager.activeTabID
        let preferences = NewTabPreferences()
        let expected = preferences.useCurrentFolder ? state.url(for: .right) : FileManager.default.homeDirectoryForCurrentUser
        let host = NSHostingView(rootView: TabBarView(panelSide: .right, font: .systemFont(ofSize: 12)).environment(state))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 50), styleMask: .titled, backing: .buffered, defer: false)
        window.contentView = host
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(150))
        let point = host.convert(NSPoint(x: host.bounds.maxX - 10, y: host.bounds.midY), to: nil)
        try click(window, at: point)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertNotEqual(manager.activeTabID, previous)
        XCTAssertEqual(state.focusedPanel, .right)
        XCTAssertEqual(manager.activeViewMode, preferences.viewMode)
        XCTAssertEqual(manager.activeTab.url.path, expected.path)
        XCTAssertEqual(state.url(for: .right).path, expected.path)
    }
    // MARK: - Click a visible control
    private func click(_ window: NSWindow, at point: NSPoint) throws {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            window.sendEvent(event)
        }
    }
}
