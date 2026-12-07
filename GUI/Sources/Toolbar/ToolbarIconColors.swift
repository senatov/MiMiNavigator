import SwiftUI

// MARK: - Toolbar icon color target
struct ToolbarIconColorTarget: Identifiable {
    let id: String
    let title: String
    let icon: String
    let defaultColor: Color
}

// MARK: - Toolbar action colors
extension ToolbarItemID {
    var colorTarget: ToolbarIconColorTarget {
        ToolbarIconColorTarget(id: rawValue, title: label, icon: systemImage, defaultColor: Color(nsColor: glyphColor))
    }
}

// MARK: - Toolbar glyph colors
extension ToolbarItemID {
    var glyphColor: NSColor {
        switch self {
        case .refresh, .findFiles, .menuBarToggle: .systemBlue
        case .hiddenFiles, .compare, .multiRename: .systemIndigo
        case .swapPanels, .network: .systemTeal
        case .connectServer, .preview: .systemPurple
        case .feedback: .systemPink
        case .settings, .memory, .threads, .buildInfo: .labelColor
        }
    }
}

// MARK: - Toolbar view mode colors
extension PanelViewMode {
    var toolbarColorTarget: ToolbarIconColorTarget {
        switch self {
        case .list:
            ToolbarIconColorTarget(id: "view.list", title: "List view", icon: "list.bullet", defaultColor: Color(nsColor: .systemBlue))
        case .thumbnail:
            ToolbarIconColorTarget(id: "view.thumbnail", title: "Thumbnail view", icon: "square.grid.2x2", defaultColor: Color(nsColor: .systemPurple))
        case .tree:
            ToolbarIconColorTarget(id: "view.tree", title: "Tree view", icon: "list.bullet.indent", defaultColor: Color(nsColor: .systemTeal))
        }
    }
}

// MARK: - Resolved toolbar icon color
extension ToolbarStore {
    // MARK: - Read override or use the system color
    func iconColor(for target: ToolbarIconColorTarget) -> Color {
        iconColorHex[target.id].flatMap { Color(hex: $0) } ?? target.defaultColor
    }
}
