import SwiftUI

// MARK: - Find Files Module Header
struct FindFilesModuleHeader: View {
    @Binding var selection: FindFilesTab
    let searchDirectory: String
    let isRemoteLocation: Bool
    private static let options: [FixedTabOption<FindFilesTab>] = [
        .init(id: .general, title: "Search", icon: "magnifyingglass"),
        .init(id: .advanced, title: "Advanced", icon: "slider.horizontal.3"),
        .init(id: .cleanup, title: "Cleanup", icon: "sparkles"),
    ]

    // MARK: - Body
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .shadow(color: Color.accentColor.opacity(0.22), radius: 3, y: 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(selection == .cleanup ? "Cleanup" : "File Search")
                    .font(.headline)
                Text(locationDescription)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 0)
            FixedTabStrip(options: Self.options, selection: selection, alignment: .trailing) { selection = $0 }
                .frame(maxWidth: 360)
                .frame(height: 32)
                .layoutPriority(1)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) {
            Rectangle().fill(DialogColors.border.opacity(0.55)).frame(height: 0.5)
        }
    }

    // MARK: - Location Description
    private var locationDescription: String {
        if selection == .cleanup && !isRemoteLocation { return "Automatic review of accessible local files" }
        return searchDirectory.isEmpty ? "Choose a location" : searchDirectory
    }
}
