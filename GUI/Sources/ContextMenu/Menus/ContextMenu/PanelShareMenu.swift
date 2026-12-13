import SwiftUI

// MARK: - Panel Share Menu
struct PanelShareMenu: View {
    let url: URL
    var includeMediaProvider = false
    let share: @MainActor () -> Void

    var body: some View {
        let candidates = CloudDriveAvailability.shareProviders + (includeMediaProvider ? [.cloudflareR2] : [])
        let providers = candidates.filter { CloudLinkProviderAvailability.isEnabled($0) }
        if providers.isEmpty {
            Button(contextTitle: "Share…", systemImage: "square.and.arrow.up", action: share)
        } else {
            Menu(contextTitle: "Share", systemImage: "square.and.arrow.up") {
                Button(contextTitle: "Share via macOS…", systemImage: "square.and.arrow.up", action: share)
                Divider()
                ForEach(providers, id: \.rawValue) { provider in
                    Button(contextTitle: "Copy View-Only Link via \(provider.rawValue)", systemImage: provider.systemImage) {
                        CloudLinkService.generateLink(for: url, provider: provider)
                    }
                }
                Divider()
                Button(contextTitle: "Cloud Settings…", systemImage: "gearshape") {
                    SettingsCoordinator.shared.openOnSection(.cloudLink)
                }
            }
        }
    }
}
