import FileModelKit
import SwiftUI

// MARK: - Item Operations Kind
enum ItemOperationsKind {
    case file, directory, link

    // MARK: - Title
    var title: String {
        switch self {
        case .file: return "File Operations"
        case .directory: return "Directory Operations"
        case .link: return "Link Operations"
        }
    }

    // MARK: - Icon
    var systemImage: String {
        switch self {
        case .file: return "doc.on.doc"
        case .directory: return "folder.fill.badge.gearshape"
        case .link: return "link"
        }
    }
}

// MARK: - Item Operations Context
struct ItemOperationsContext {
    let files: [CustomFile]
    let location: MenuLocation
    let folders: [URL]
    let kind: ItemOperationsKind
}

// MARK: - Item Operations Menu
/// Groups transfer and creation commands into one per-type submenu.
/// Local-only commands (Copy To, Move To, Shelf, Create Archive) require a local
/// source; remote and in-archive menus keep their existing direct commands.
struct ItemOperationsMenu: View {
    let context: ItemOperationsContext
    let panel: FavPanelSide
    let openOtherPanel: @MainActor () -> Void
    let duplicate: @MainActor () -> Void
    let makeAlias: (@MainActor () -> Void)?

    // MARK: - Body
    var body: some View {
        Menu(contextTitle: context.kind.title, systemImage: context.kind.systemImage) {
            Button(contextTitle: "Open in Other Panel", systemImage: "arrow.left.arrow.right.square", action: openOtherPanel)
            if context.location.local {
                TransferMenu(files: context.files, panel: panel, location: context.location, folders: context.folders, move: false)
                TransferMenu(files: context.files, panel: panel, location: context.location, folders: context.folders, move: true)
            }
            Button(contextTitle: "Duplicate", systemImage: "plus.square.on.square", action: duplicate)
            if let makeAlias {
                Button(contextTitle: "Make Alias", systemImage: "link", action: makeAlias)
            }
            if context.location.local {
                ShelfCommand(files: context.files, panel: panel, directory: context.location.source)
                ArchiveCreationMenu(files: context.files, panel: panel)
            }
        }
    }
}
