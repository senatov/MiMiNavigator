// SettingsPanelsPane.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 24.02.2026.
// Copyright © 2026 Senatov. All rights reserved.

import SwiftUI

// MARK: - ════════════════════════════════════════════
// MARK:   Panels
// MARK: - ════════════════════════════════════════════

struct SettingsPanelsPane: View {

    @State private var prefs = UserPreferences.shared

    private func prefBinding<T>(_ keyPath: WritableKeyPath<PreferencesSnapshot, T>) -> Binding<T> {
        Binding(
            get: { prefs.snapshot[keyPath: keyPath] },
            set: {
                prefs.snapshot[keyPath: keyPath] = $0
                AppStateProvider.shared?.applyPreferencesFromSnapshot()
            }
        )
    }

    private var showHiddenFilesBinding: Binding<Bool> {
        Binding(
            get: { prefs.snapshot.showHiddenFiles },
            set: { AppStateProvider.shared?.setShowHiddenFiles($0) }
        )
    }

    private var excludeDirectoriesFromSortingBinding: Binding<Bool> {
        Binding(
            get: { prefs.snapshot.excludeDirectoriesFromSorting ?? true },
            set: {
                prefs.snapshot.excludeDirectoriesFromSorting = $0
                AppStateProvider.shared?.applyPreferencesFromSnapshot()
            }
        )
    }

    // MARK: - Paired Row and Icon Sizes
    private var rowDensityBinding: Binding<String> {
        Binding(get: { prefs.snapshot.rowDensity }, set: { value in
            guard let density = FilePanelStyle.RowDensity(rawValue: value) else { return }
            var snapshot = prefs.snapshot
            snapshot.rowDensity = value
            snapshot.iconSize = density.preferredIcon
            prefs.snapshot = snapshot
        })
    }

    // MARK: - Fit Explicit Icon Choice
    private var iconSizeBinding: Binding<String> {
        Binding(get: { prefs.snapshot.iconSize }, set: { value in
            var snapshot = prefs.snapshot
            snapshot.iconSize = value
            if value == "large", FilePanelStyle.baseRowHeight < 26 {
                snapshot.rowDensity = "relaxed"
            } else if value == "medium", FilePanelStyle.baseRowHeight < 22 {
                snapshot.rowDensity = "normal"
            }
            prefs.snapshot = snapshot
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {

            // ── Row density ──────────────────────────────────
            SettingsGroupBox {
                VStack(spacing: 0) {
                    SettingsRow(label: "Row height:", help: "Row height in List and Tree views. Each height selects a matching icon size.") {
                        Picker("", selection: rowDensityBinding) {
                            ForEach(FilePanelStyle.RowDensity.allCases, id: \.rawValue) { d in
                                Text(d.label).tag(d.rawValue)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 200)
                    }
                    Divider().padding(.leading, 0)

                    SettingsRow(label: "Icon size:", help: "Larger icons increase row height if needed. Icons are rendered for the current display.") {
                        Picker("", selection: iconSizeBinding) {
                            Text("16 pt").tag("small")
                            Text("20 pt").tag("medium")
                            Text("24 pt").tag("large")
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(maxWidth: 220)
                    }
                    Text("Row height sets the icon size in List and Tree views. Larger icons raise the row height if needed.")
                        .font(.caption).foregroundStyle(.secondary)
                        .padding(.bottom, 10)
                }
            }
            // ── Files display ───────────────────────────────
            SettingsGroupBox {
                VStack(spacing: 0) {
                    SettingsRow(label: "Hidden files:", help: "Show files and folders starting with dot (.)") {
                        Toggle("Show hidden files (.dotfiles)", isOn: showHiddenFilesBinding)
                            .toggleStyle(.checkbox)
                    }
                    Divider()
                    SettingsRow(label: "Extensions:", help: "Always show file extensions") {
                        Toggle("Always show file extensions", isOn: prefBinding(\.showExtensions))
                            .toggleStyle(.checkbox)
                    }
                    Divider()
                    SettingsRow(label: "Icons:", help: "Show file and folder icons in List and Tree views") {
                        Toggle("Show icons in List and Tree views", isOn: prefBinding(\.showIcons))
                            .toggleStyle(.checkbox)
                    }
                    Divider()
                    SettingsRow(label: "Folder sizes:", help: "Calculate and show folder sizes (slower, uses du)") {
                        Toggle("Calculate folder sizes", isOn: prefBinding(\.calculateSizes))
                            .toggleStyle(.checkbox)
                        if prefs.snapshot.calculateSizes {
                            Text("May slow down large directories")
                                .font(.system(size: 11))
                                .foregroundStyle(.orange)
                                .padding(.leading, 8)
                        }
                    }
                    Divider()
                    SettingsRow(label: "Active panel:", help: "Highlight border of the focused panel") {
                        Toggle("Highlight active panel border", isOn: prefBinding(\.highlightBorder))
                            .toggleStyle(.checkbox)
                    }
                }
            }

            // ── Sorting ──────────────────────────────────────
            PanelSortPresentationSettings(selection: Binding(
                get: { prefs.snapshot.panelSortPresentation ?? .columnHeaders },
                set: { prefs.snapshot.panelSortPresentation = $0 }
            ))
            SettingsGroupBox {
                VStack(spacing: 0) {
                    SettingsRow(label: "Files:", help: "Choose how files are sorted. This does not affect folders when the separate folder rule is enabled.") {
                        HStack(spacing: 12) {
                            Picker("", selection: prefBinding(\.defaultSort)) {
                                Text("Name").tag("name")
                                Text("Date").tag("date")
                                Text("Size").tag("size")
                                Text("Type").tag("type")
                            }
                            .labelsHidden()
                            .frame(width: 110)
                            Picker("", selection: prefBinding(\.sortAscending)) {
                                Text("↑ Ascending").tag(true)
                                Text("↓ Descending").tag(false)
                            }
                            .labelsHidden()
                            .frame(width: 130)
                        }
                    }
                    Divider()
                    SettingsRow(label: "Folders:", help: "Keep folders above files and always sort their names alphabetically from A to Z.") {
                        VStack(alignment: .leading, spacing: 3) {
                            Toggle("Keep folders first, sorted A → Z", isOn: excludeDirectoriesFromSortingBinding)
                                .toggleStyle(.checkbox)
                            Text(prefs.snapshot.excludeDirectoriesFromSorting ?? true
                                ? "File sorting applies only to files."
                                : "Folders follow the selected file sort and direction.")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            // ── Date & Size format ───────────────────────────
            SettingsGroupBox {
                VStack(spacing: 0) {
                    SettingsRow(label: "Date format:", help: "How dates are shown in file list columns") {
                        Picker("", selection: prefBinding(\.dateFormat)) {
                            Text("System (01.12.2014 11:56)").tag("system")
                            Text("Short (01.12.14 11:56)").tag("short")
                            Text("With seconds (01.12.2014 11:56:33)").tag("seconds")
                            Text("Date only (01.12.2014)").tag("dateOnly")
                            Text("ISO (2014-12-01 11:56)").tag("iso")
                            Text("Relative (Today, 11:56)").tag("relative")
                        }
                        .labelsHidden()
                        .frame(width: 240)
                    }
                    Divider()
                    SettingsRow(label: "Size format:", help: "Choose the base and units used in file list columns") {
                        Picker("", selection: Binding(
                            get: { prefs.snapshot.sizeFormat ?? "system" },
                            set: { prefs.snapshot.sizeFormat = $0 }
                        )) {
                            Text("System (Finder)").tag("system")
                            Text("Decimal (1000: KB, MB)").tag("decimal")
                            Text("Binary (1024: KB, MB)").tag("binary")
                            Text("Exact bytes").tag("bytes")
                        }
                        .labelsHidden()
                        .frame(width: 240)
                    }
                    Divider()
                    SettingsRow(label: "Size display:", help: "Override the selected size format with whole KB") {
                        Toggle("Always show size in KB", isOn: prefBinding(\.showSizeInKB))
                            .toggleStyle(.checkbox)
                    }
                }
            }

            SettingsGroupBox {
                SettingsRow(label: "Thumbnail map:", help: "Map opened when you click the globe below a photo.") {
                    Picker("Thumbnail map", selection: $prefs.snapshot.photoMapProvider) {
                        ForEach(PhotoMapProvider.allCases, id: \.self) { provider in
                            Text(provider.title).tag(provider)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 240)
                }
            }

            // ── Navigation ───────────────────────────────────
            SettingsGroupBox {
                VStack(spacing: 0) {
                    SettingsRow(label: "History delay:", help: "Keep a directory in Navigation History only after this many seconds. Choose 0 to record immediately.") {
                        Stepper(value: $prefs.snapshot.historyDelay, in: 0...60) {
                            Text("\(prefs.snapshot.historyDelay) s").monospacedDigit()
                        }
                        .accessibilityLabel("History delay in seconds")
                        .frame(width: 110)
                    }
                    Divider()
                    SettingsRow(label: "Open on:", help: "Open files and folders with single or double click") {
                        Picker("", selection: prefBinding(\.openOnSingleClick)) {
                            Text("Double click").tag(false)
                            Text("Single click").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(maxWidth: 220)
                    }
                }
            }
        }
    }
}
