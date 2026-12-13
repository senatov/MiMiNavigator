import AppKit
import SwiftUI

// MARK: - Context Menu Label
struct ContextMenuLabel: View {
    let title: String
    let systemImage: String

    nonisolated init(_ title: String, systemImage: String) {
        self.title = title
        self.systemImage = systemImage
    }

    var body: some View {
        Label {
            Text(title)
        } icon: {
            ContextMenuSymbol(name: systemImage)
        }
        .labelStyle(.titleAndIcon)
    }
}

// MARK: - Context Menu Symbol
struct ContextMenuSymbol: View {
    let name: String

    var body: some View {
        Image(nsImage: ContextMenuIcon.image(name))
            .renderingMode(.original)
            .accessibilityHidden(true)
    }
}

// MARK: - Context Menu Buttons
extension Button where Label == ContextMenuLabel {
    @MainActor
    init(contextTitle title: String, systemImage: String, action: @escaping @MainActor () -> Void) {
        self.init(action: action) { ContextMenuLabel(title, systemImage: systemImage) }
    }
}

// MARK: - Context Submenus
extension Menu where Label == ContextMenuLabel {
    @MainActor
    init(contextTitle title: String, systemImage: String, @ViewBuilder content: () -> Content) {
        self.init(content: content) { ContextMenuLabel(title, systemImage: systemImage) }
    }
}
