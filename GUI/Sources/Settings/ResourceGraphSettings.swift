import SwiftUI

// MARK: - Resource graph settings
struct ResourceGraphSettings: View {
    @State private var preferences = UserPreferences.shared

    // MARK: - Body
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Show resource graphs", isOn: binding(\.resourceGraphsEnabled, default: true))
            VStack(alignment: .leading, spacing: 6) {
                ResourceGraphSettingsRow(
                    title: "Memory", enabled: binding(\.memoryGraphEnabled, default: preferences.memoryGraphEnabled),
                    interval: interval(\.toolbarMemoryGraphInterval, default: 5),
                    bars: binding(\.memoryGraphColorHex, default: nil),
                    appearance: binding(\.memoryGraphAppearance, default: ResourceGraphPreferences()),
                    defaultTint: ResourceChartDrawing.footprint
                )
                ResourceGraphSettingsRow(
                    title: "Threads", enabled: binding(\.threadsGraphEnabled, default: preferences.threadsGraphEnabled),
                    interval: interval(\.toolbarThreadsGraphInterval, default: 10),
                    bars: binding(\.threadsGraphColorHex, default: nil),
                    appearance: binding(\.threadsGraphAppearance, default: ResourceGraphPreferences()),
                    defaultTint: ResourceChartDrawing.threads
                )
            }
            .disabled(preferences.snapshot.resourceGraphsEnabled == false)
        }
    }

    // MARK: - Preference binding
    private func binding<Value>(_ key: WritableKeyPath<PreferencesSnapshot, Value?>, default fallback: Value) -> Binding<Value> {
        Binding(get: { preferences.snapshot[keyPath: key] ?? fallback }, set: { preferences.snapshot[keyPath: key] = $0 })
    }

    // MARK: - Optional color binding
    private func binding(_ key: WritableKeyPath<PreferencesSnapshot, String?>, default fallback: String?) -> Binding<String?> {
        Binding(get: { preferences.snapshot[keyPath: key] ?? fallback }, set: { preferences.snapshot[keyPath: key] = $0 })
    }

    // MARK: - Sampling interval binding
    private func interval(_ key: WritableKeyPath<PreferencesSnapshot, Double?>, default fallback: Double) -> Binding<Double> {
        Binding(
            get: { ResourceGraphPreferences.samplingInterval(preferences.snapshot[keyPath: key] ?? fallback) },
            set: { preferences.snapshot[keyPath: key] = $0 }
        )
    }
}

// MARK: - Resource graph settings row
private struct ResourceGraphSettingsRow: View {
    let title: String
    @Binding var enabled: Bool
    @Binding var interval: Double
    @Binding var bars: String?
    @Binding var appearance: ResourceGraphPreferences
    let defaultTint: Color

    // MARK: - Body
    var body: some View {
        DisclosureGroup {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 5) {
                GridRow {
                    Text("Value")
                    fontSize("Value size", sizes: ResourceGraphPreferences.valueSizes, selection: $appearance.valueSize, fallback: 26)
                    color("Value color", hex: $appearance.valueColorHex, fallback: .primary)
                }
                GridRow {
                    Text("Labels")
                    fontSize("Label size", sizes: ResourceGraphPreferences.captionSizes, selection: $appearance.captionSize, fallback: 10)
                    color("Label color", hex: $appearance.captionColorHex, fallback: tint)
                }
                GridRow {
                    Text("Bars")
                    color("Bar color", hex: $bars, fallback: defaultTint)
                }
                GridRow {
                    Text("Top line")
                    color("Top line color", hex: $appearance.lineColorHex, fallback: tint)
                }
            }
            .padding(.vertical, 5)
        } label: {
            HStack(spacing: 10) {
                Toggle(title, isOn: $enabled)
                    .toggleStyle(.checkbox)
                    .frame(width: 72, alignment: .leading)
                Picker("\(title) sampling interval", selection: $interval) {
                    ForEach(ResourceGraphPreferences.intervals, id: \.self) { seconds in
                        Text("\(seconds, format: .number.precision(.fractionLength(0...1))) s").tag(seconds)
                    }
                }
                .labelsHidden()
                .frame(width: 84)
            }
        }
    }

    private var tint: Color { bars.flatMap { Color(hex: $0) } ?? defaultTint }

    // MARK: - Font size picker
    private func fontSize(_ label: String, sizes: [Double], selection: Binding<Double?>, fallback: Double) -> some View {
        Picker("\(title) \(label.lowercased())", selection: Binding(
            get: { selection.wrappedValue ?? fallback }, set: { selection.wrappedValue = $0 }
        )) {
            ForEach(sizes, id: \.self) { size in
                Text("\(Int(size)) pt").tag(size)
            }
        }
        .labelsHidden()
        .frame(width: 84)
    }

    // MARK: - Graph color picker
    private func color(_ label: String, hex: Binding<String?>, fallback: Color) -> some View {
        ColorPicker("\(title) \(label.lowercased())", selection: Binding(
            get: { hex.wrappedValue.flatMap { Color(hex: $0) } ?? fallback },
            set: { if let value = $0.toHex() { hex.wrappedValue = value } }
        ), supportsOpacity: false)
        .labelsHidden()
    }
}
