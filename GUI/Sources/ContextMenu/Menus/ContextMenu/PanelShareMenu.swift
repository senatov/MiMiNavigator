import SwiftUI

// MARK: - Panel Share Menu
struct PanelShareMenu: View {
    let url: URL
    var includeMediaProvider = false
    let share: () -> Void

    var body: some View {
        let candidates = CloudDriveAvailability.shareProviders + (includeMediaProvider ? [.cloudflareR2] : [])
        let providers = candidates.filter { CloudLinkProviderAvailability.isEnabled($0) }
        if providers.isEmpty {
            Button("Share…", systemImage: "square.and.arrow.up", action: share)
        } else {
            Menu("Share", systemImage: "square.and.arrow.up") {
                Button("Share via macOS…", systemImage: "square.and.arrow.up", action: share)
                Divider()
                ForEach(providers, id: \.rawValue) { provider in
                    Button("Copy View-Only Link via \(provider.rawValue)", systemImage: provider.systemImage) {
                        CloudLinkService.generateLink(for: url, provider: provider)
                    }
                }
                Divider()
                Button("Cloud Settings…", systemImage: "gearshape") {
                    SettingsCoordinator.shared.openOnSection(.cloudLink)
                }
            }
        }
    }
}
