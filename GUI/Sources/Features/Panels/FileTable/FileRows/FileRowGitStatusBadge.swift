import SwiftUI

// MARK: - File Row Git Status Badge
struct FileRowGitStatusBadge: View {
    let isDirectory: Bool
    let state: GitFileState
    let repositoryRoot: URL
    let isRepositoryRoot: Bool

    var body: some View {
        GitStatusBadge(state: state, isRepositoryRoot: isRepositoryRoot, isDirectory: isDirectory)
            .contentShape(Rectangle())
            .highPriorityGesture(TapGesture(count: 2).onEnded { openPreferredClient() })
            .help("Git: \(state.title). Double-click to open preferred Git client. Right-click for Git actions.")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Git status: \(state.title)")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { openPreferredClient() }
            .contextMenu { gitClientMenu(repository: repositoryRoot) }
            .anchorPreference(key: FileMenuExclusion.self, value: .bounds) { $0 }
    }

    // MARK: - Open Preferred Git Client
    private func openPreferredClient() {
        GitClientRegistry.shared.openPreferred(repository: repositoryRoot)
    }
}
