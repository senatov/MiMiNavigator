// SettingsTabsPane.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.

import AppKit
import SwiftUI

// MARK: - Tabs Settings
struct SettingsTabsPane: View {
    @State private var prefs = UserPreferences.shared
    @State private var fontPanel = SettingsFontPanel()
    private var tabFont = TabFontPreference()
    @AppStorage("tabs.appearance.separatorColor") private var separatorColor = TabAppearance.separatorColor
    @AppStorage("tabs.appearance.separatorWidth") private var separatorWidth = TabAppearance.separatorWidth
    @AppStorage("tabs.appearance.separatorShadow") private var separatorShadow = TabAppearance.separatorShadow
    @AppStorage("tabs.appearance.bottomRadius") private var bottomRadius = TabAppearance.bottomRadius
    @AppStorage("tabs.appearance.inactivePanelOpacity") private var inactivePanelOpacity = TabAppearance.inactivePanelOpacity
    @AppStorage("tabs.appearance.focusedBackground") private var focusedBackground = TabAppearance.focusedBackground
    @AppStorage("tabs.appearance.unfocusedBackground") private var unfocusedBackground = TabAppearance.unfocusedBackground
    @AppStorage("tabs.appearance.focusedText") private var focusedText = TabAppearance.focusedText
    @AppStorage("tabs.appearance.unfocusedText") private var unfocusedText = TabAppearance.unfocusedText

    // MARK: - Preference Binding
    private func prefBinding<T>(_ keyPath: WritableKeyPath<PreferencesSnapshot, T>) -> Binding<T> {
        Binding(
            get: { prefs.snapshot[keyPath: keyPath] },
            set: {
                prefs.snapshot[keyPath: keyPath] = $0
                AppStateProvider.shared?.applyPreferencesFromSnapshot()
            }
        )
    }

    // MARK: - Body
    var body: some View {
        let font = tabFont.font
        VStack(alignment: .leading, spacing: 16) {
            NewTabSettingsGroup()
            SettingsGroupBox {
                VStack(spacing: 0) {
                    SettingsRow(label: "Restore tabs:", help: "Reopen tabs from the last session on launch") {
                        Toggle("Restore tabs on launch", isOn: prefBinding(\.tabsRestoreOnLaunch)).toggleStyle(.checkbox)
                    }
                    Divider()
                    SettingsRow(label: "Close button:", help: "Show the close button on active or hovered tabs") {
                        Toggle("Show close button on tabs", isOn: prefBinding(\.tabsShowCloseButton)).toggleStyle(.checkbox)
                    }
                    Divider()
                    SettingsRow(label: "Max open tabs:", help: "Maximum number of tabs per panel") {
                        HStack(spacing: 10) {
                            Slider(value: prefBinding(\.tabsMaxTabs), in: 2...64, step: 1).frame(width: 140)
                            Text("\(Int(prefs.snapshot.tabsMaxTabs))").monospacedDigit().frame(width: 28)
                        }
                    }
                }
            }
            SettingsGroupBox {
                VStack(spacing: 0) {
                    SettingsRow(label: "Tab font:", help: "Choose the font for file panel and Find Files tabs in the macOS Fonts panel") {
                        HStack(spacing: 10) {
                            Button("Choose Font…") {
                                fontPanel.show(font: font, onChange: tabFont.store)
                            }
                            Text("\(font.displayName ?? font.fontName), \(font.pointSize.formatted()) pt")
                                .foregroundStyle(SettingsVisualStyle.secondaryText)
                        }
                    }
                    Divider()
                    sliderRow("Bottom corner radius:", value: $bottomRadius, range: 4...12, format: "%.0f pt")
                    Divider()
                    sliderRow("Inactive panel fill:", value: $inactivePanelOpacity, range: 0.2...1, format: "%.0f%%", multiplier: 100)
                    Divider()
                    colorRow("Active panel background:", hex: $focusedBackground, fallback: TabAppearance.focusedBackground)
                    Divider()
                    colorRow("Inactive panel background:", hex: $unfocusedBackground, fallback: TabAppearance.unfocusedBackground)
                    Divider()
                    colorRow("Active panel text:", hex: $focusedText, fallback: TabAppearance.focusedText)
                    Divider()
                    colorRow("Inactive panel text:", hex: $unfocusedText, fallback: TabAppearance.unfocusedText)
                }
            }
            SettingsGroupBox {
                VStack(spacing: 0) {
                    colorRow("Separator color:", hex: $separatorColor, fallback: TabAppearance.separatorColor)
                    Divider()
                    sliderRow("Separator thickness:", value: $separatorWidth, range: 0.25...2, format: "%.2f pt", step: 0.25)
                    Divider()
                    sliderRow("Separator shadow:", value: $separatorShadow, range: 0...0.5, format: "%.0f%%", multiplier: 100)
                }
            }
            SettingsGroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Preview").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    HStack(spacing: 14) {
                        TabAppearancePreview(title: "Active panel", focused: true, font: font)
                        TabAppearancePreview(title: "Inactive panel", focused: false, font: font)
                    }
                }
            }
            HStack {
                Spacer()
                DownToolbarButtonView(title: "Reset tab appearance", systemImage: "arrow.counterclockwise", iconTint: .blue) { resetAppearance() }
            }
        }
        .onDisappear { fontPanel.close() }
    }

    // MARK: - Appearance Controls
    private func sliderRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, format: String, multiplier: Double = 1, step: Double? = nil) -> some View {
        SettingsRow(label: title, help: title) {
            HStack(spacing: 10) {
                Slider(value: value, in: range, step: step ?? (multiplier == 100 ? 0.05 : 1)).frame(width: 140)
                Text(String(format: format, value.wrappedValue * multiplier))
                    .monospacedDigit().foregroundStyle(SettingsVisualStyle.secondaryText)
            }
        }
    }

    private func colorRow(_ title: String, hex: Binding<String>, fallback: String) -> some View {
        SettingsRow(label: title, help: title) {
            HStack(spacing: 8) {
                ColorPicker("", selection: Binding(
                    get: { Color(hex: hex.wrappedValue) ?? Color(hex: fallback) ?? .primary },
                    set: { hex.wrappedValue = $0.toHex() ?? fallback }
                )).labelsHidden().frame(width: 30)
                Text(hex.wrappedValue.uppercased()).font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(SettingsVisualStyle.secondaryText)
            }
        }
    }

    // MARK: - Reset
    private func resetAppearance() {
        fontPanel.close()
        tabFont.reset()
        separatorColor = TabAppearance.separatorColor
        separatorWidth = TabAppearance.separatorWidth
        separatorShadow = TabAppearance.separatorShadow
        bottomRadius = TabAppearance.bottomRadius
        inactivePanelOpacity = TabAppearance.inactivePanelOpacity
        focusedBackground = TabAppearance.focusedBackground
        unfocusedBackground = TabAppearance.unfocusedBackground
        focusedText = TabAppearance.focusedText
        unfocusedText = TabAppearance.unfocusedText
    }
}

// MARK: - Tab Appearance Preview
private struct TabAppearancePreview: View {
    let title: String
    let focused: Bool
    let font: NSFont

    // MARK: - Body
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 0) {
                tab("Documents", selected: true)
                TabSeparator()
                tab("Downloads", selected: false)
            }
        }
    }

    // MARK: - Preview Tab
    private func tab(_ title: String, selected: Bool) -> some View {
        TabFace(title: title, systemIcon: "folder", font: font, isSelected: selected, isFocused: focused)
    }
}

// MARK: - New tab settings
struct NewTabSettingsGroup: View {
    @AppStorage(NewTabPreferences.currentFolderKey) private var useCurrentFolder = false
    @AppStorage(NewTabPreferences.viewModeKey) private var viewMode: PanelViewMode = .list

    var body: some View {
        SettingsGroupBox {
            VStack(spacing: 0) {
                SettingsRow(label: "New tab folder:", help: "Choose where New Tab opens in either panel") {
                    Picker("New tab folder", selection: $useCurrentFolder) {
                        Text("Home Folder (~/)").tag(false)
                        Text("Current Folder").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                Divider()
                SettingsRow(label: "New tab view:", help: "Choose the starting view for new tabs") {
                    Picker("New tab view", selection: $viewMode) {
                        Text("List").tag(PanelViewMode.list)
                        Text("Thumbnails").tag(PanelViewMode.thumbnail)
                        Text("Tree").tag(PanelViewMode.tree)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
            }
        }
    }
}
