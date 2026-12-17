import SwiftUI

// MARK: - Toolbar icon color editor
struct ToolbarIconColorEditor: View {
    @State private var store = ToolbarStore.shared
    @State private var showsColors = false
    @State private var selectedID = ToolbarItemID.refresh.rawValue
    @State private var hexDraft = ""

    private var targets: [ToolbarIconColorTarget] {
        store.customizableItems.map(\.colorTarget)
            + PanelViewMode.allCases.map(\.toolbarColorTarget)
            + [ToolbarItemID.menuBarToggle.colorTarget]
    }

    // MARK: - Body
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("Icon Colors", isOn: $showsColors)
                .toggleStyle(.button)
            if showsColors, let target = targets.first(where: { $0.id == selectedID }) {
                HStack {
                    Picker("Toolbar button", selection: $selectedID) {
                        ForEach(targets) { option in
                            Label(option.title, systemImage: option.icon).tag(option.id)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 200)
                    ColorPicker("Icon color", selection: color(for: target), supportsOpacity: false)
                        .labelsHidden()
                        .accessibilityLabel("\(target.title) icon color")
                }
                HStack {
                    TextField("Hex color", text: $hexDraft, prompt: Text("#RRGGBB"))
                        .accessibilityLabel("Hex color")
                        .frame(width: 84)
                        .onSubmit(applyHex)
                    Button("Apply", action: applyHex)
                        .disabled(normalizedHex == nil)
                    Button("Use Default") { store.setIconColor(nil, for: target.id) }
                        .disabled(store.iconColorHex[target.id] == nil)
                }
            }
        }
        .onChange(of: selectedID, initial: true) { _, id in hexDraft = store.iconColorHex[id] ?? "" }
        .onChange(of: store.iconColorHex) { _, colors in hexDraft = colors[selectedID] ?? "" }
    }

    private var normalizedHex: String? {
        let value = hexDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = value.hasPrefix("#") ? String(value.dropFirst()) : value
        guard digits.count == 6, UInt32(digits, radix: 16) != nil else { return nil }
        return "#" + digits.uppercased()
    }

    // MARK: - Apply an exact hexadecimal color
    private func applyHex() {
        guard let normalizedHex else { return }
        store.setIconColor(normalizedHex, for: selectedID)
    }

    // MARK: - Persist the selected swatch
    private func color(for target: ToolbarIconColorTarget) -> Binding<Color> {
        Binding(get: { store.iconColor(for: target) }, set: { color in
            if let hex = color.toHex() { store.setIconColor(hex, for: target.id) }
        })
    }
}
