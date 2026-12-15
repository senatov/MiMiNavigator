import SwiftUI

// MARK: - Window appearance controls
struct WindowMaterialSettings: View {
    private var preferences = WindowMaterialPreferences()

    var body: some View {
        SettingsGroupBox {
            VStack(spacing: 0) {
                SettingsRow(label: "Window Materials:", help: "Choose the background for windows and dialogs", labelWidth: 140) {
                    ViewThatFits(in: .horizontal) {
                        stylePicker.pickerStyle(.segmented).fixedSize()
                        stylePicker.pickerStyle(.menu).frame(maxWidth: 185)
                    }
                }
                Divider()
                SettingsRow(label: "Surface Wash:", help: "How strongly the app’s surfaces cover the glass", labelWidth: 140) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Slider(value: preferences.$wash, in: 0...1) {
                                Text("Surface Wash")
                            }
                            .labelsHidden()
                            .accessibilityValue(preferences.coverage.formatted(.percent.precision(.fractionLength(0))))
                            Text(preferences.coverage, format: .percent.precision(.fractionLength(0)))
                                .monospacedDigit()
                                .frame(width: 48, alignment: .trailing)
                        }
                        .disabled(!preferences.effectiveStyle.usesWash)
                        Text(caption)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var stylePicker: some View {
        Picker("Window Materials", selection: preferences.$style) {
            ForEach(WindowMaterialStyle.allCases, id: \.self) { style in
                Text(style.rawValue).tag(style)
            }
        }
        .labelsHidden()
    }

    private var caption: String {
        if preferences.style != preferences.effectiveStyle {
            return "Reduce Transparency is enabled in macOS. Windows use Solid."
        }
        return preferences.style.usesWash
            ? "Higher values cover more of the glass with the app’s background colors."
            : "Choose Liquid Glass or Translucent to adjust Surface Wash."
    }
}
