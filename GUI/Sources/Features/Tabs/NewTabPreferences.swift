import FileModelKit
import Foundation

// MARK: - New tab preferences
struct NewTabPreferences {
    static let currentFolderKey = "tabs.new.useCurrentFolder"
    static let viewModeKey = "tabs.new.viewMode"
    let useCurrentFolder: Bool
    let viewMode: PanelViewMode

    // MARK: - Read preferences
    init(defaults: UserDefaults = .standard) {
        useCurrentFolder = defaults.bool(forKey: Self.currentFolderKey)
        viewMode = defaults.string(forKey: Self.viewModeKey).flatMap(PanelViewMode.init(rawValue:)) ?? .list
    }
}

// MARK: - New tab navigation
extension AppState {
    // MARK: - Open a blank tab
    func openNewTab(on panel: FavPanelSide) {
        changeTab(on: panel) { manager in
            guard manager.addBlankTab(currentFolder: url(for: panel)) != nil else { return }
            focusedPanel = panel
        }
    }

    // MARK: - Follow the active tab across menu, keyboard and pointer actions
    func changeTab(on panel: FavPanelSide, _ change: (TabManager) -> Void) {
        let manager = tabManager(for: panel)
        let previousID = manager.activeTabID
        change(manager)
        guard manager.activeTabID != previousID else { return }
        let tab = manager.activeTab
        Task { @MainActor in
            guard manager.activeTabID == tab.id, manager.activeTab.url == tab.url else { return }
            await navigateToDirectory(Self.pathString(for: tab.url), on: panel)
            guard manager.activeTabID == tab.id else { return }
            AutoFitScheduler.shared.schedulePresentationFit(panel: panel, appState: self)
        }
    }
}
