import SwiftUI

// MARK: - Toolbar preferences
struct SettingsToolbarPane: View {
    @State private var store = ToolbarStore.shared
    @State private var confirmingReset = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            GroupBox("Appearance") {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 10) {
                        Picker("Show", selection: $store.labelStyle) {
                            ForEach(ToolbarLabelStyle.allCases) { style in
                                Text(style.title).tag(style)
                            }
                        }
                        .pickerStyle(.segmented)
                        .fixedSize()
                        Toggle("Show Menu Bar", isOn: $store.menuBarVisible).toggleStyle(.switch)
                    }
                    Divider()
                    ToolbarIconColorEditor()
                }
            }
            GroupBox("Toolbar Buttons") {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Use the arrows to change the order. Keep at least one button visible.")
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button("Reset Layout…") { confirmingReset = true }
                    }
                    .padding(.bottom, 6)
                    ForEach(store.customizableItems) { item in
                        Divider()
                        row(item)
                    }
                }
            }
        }
        .confirmationDialog("Reset toolbar layout?", isPresented: $confirmingReset, titleVisibility: .visible) {
            Button("Reset Layout") { store.resetToDefaults() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Restore the default buttons, order, labels and menu bar. Custom icon colors will be kept.")
        }
    }

    // MARK: - Keep hidden commands in place so their switches never jump
    private func row(_ item: ToolbarItemID) -> some View {
        let visible = store.customizableVisibleItems
        let index = visible.firstIndex(of: item)
        return HStack(spacing: 10) {
            Image(systemName: item.systemImage)
                .foregroundStyle(store.iconColor(for: item.colorTarget))
                .font(.system(size: 16, weight: .medium))
                .frame(width: 26)
                .accessibilityHidden(true)
            Text(item.label)
            Spacer()
            moveButton(item, target: (index ?? 0) - 1, earlier: true)
            moveButton(item, target: (index ?? visible.count) + 1, earlier: false)
            Toggle("Show \(item.label)", isOn: Binding(
                get: { store.visibleIDs.contains(item) },
                set: { if $0 != store.visibleIDs.contains(item) { store.toggleVisibility(item) } }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .disabled(index != nil && visible.count <= ToolbarStore.minVisibleCount)
            .padding(.leading, 8)
        }
        .frame(minHeight: 36)
    }

    // MARK: - Single-press ordering
    private func moveButton(_ item: ToolbarItemID, target: Int, earlier: Bool) -> some View {
        let title = "Move \(item.label) " + (earlier ? "earlier" : "later")
        return Button {
            store.moveVisibleItem(item, toVisibleIndex: target)
        } label: {
            Image(systemName: earlier ? "chevron.up" : "chevron.down")
                .frame(width: 32, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(title))
        .help(title)
        .disabled(!store.customizableVisibleItems.indices.contains(target))
    }
}
