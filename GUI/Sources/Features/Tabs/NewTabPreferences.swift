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
        let manager = tabManager(for: panel)
        let previousID = manager.activeTabID
        let tab = manager.addBlankTab(currentFolder: url(for: panel))
        guard tab.id != previousID else { return }
        focusedPanel = panel
        Task { @MainActor in
            guard manager.activeTabID == tab.id else { return }
            await navigateToDirectory(Self.pathString(for: tab.url), on: panel)
            guard manager.activeTabID == tab.id else { return }
            AutoFitScheduler.shared.schedulePresentationFit(panel: panel, appState: self)
        }
    }
}
