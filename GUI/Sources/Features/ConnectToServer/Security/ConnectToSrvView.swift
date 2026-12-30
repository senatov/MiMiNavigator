// ConnToSrvrView.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: "Connect to Server" dialog — SFTP/FTP/SMB/AFP bookmark manager.
//   Aesthetic unified with SettingsWindowView: HSplitView sidebar + content pane,
//   DialogColors background, SettingsGroupBox/SettingsRow form layout, sectionTitleBar.
//   Left sidebar: ForkLift-style server list with +/− footer.
//   Right pane: grouped connection form (SettingsGroupBox / SettingsRow).

import AppKit
import SwiftUI

// MARK: - ConnToSrvrView

struct ConnToSrvrView: View {

    var onConnect: ((URL, String) -> Void)?
    var onDisconnect: (() -> Void)?
    var onDismiss: (() -> Void)?

    @State var store = RemoteServerStore.shared
    @State var connectionManager = RemoteConnectionManager.shared
    @State var selectedID: RemoteServer.ID?
    @State var draft = RemoteServer()
    @State var passwordLoadTask: Task<Void, Never>?
    @State var password: String = ""
    @State var keepPassword: Bool = true
    @State var isConnecting: Bool = false
    @State var connectTask: Task<Void, Never>?
    @State var showPassword: Bool = false
    @State var connectionError: String = ""
    @State var showSaveFlash: Bool = false
    @State var saveFlashIcon: String = "checkmark.circle.fill"
    @State var saveFlashColor: Color = .green
    @State var nameWasManuallyEdited: Bool = false
    @State var sidebarWidth: CGFloat = Layout.idealSidebarWidth
    @State var lastCommittedSidebarWidth: CGFloat = Layout.idealSidebarWidth

    @FocusState var focusedField: FormField?
    @Namespace var focusNamespace
    @State var isDividerHovered: Bool = false
    @State var isDividerDragging: Bool = false
    @State var isDividerCursorActive: Bool = false

    // MARK: - Unsaved Changes Guard

    @State var pendingExit: ConnToSrvrPendingExit?
    @State var showUnsavedChangesAlert: Bool = false
    @State var pendingAutoConnect: Bool = false
    @State var appliedPassword: String = ""
    @State var appliedKeepPassword: Bool = true

    enum FormField: Hashable {
        case name, host, port, remotePath, user, password, keyPath
    }

    private static let dividerHoverTintOpacity: Double = 0.10
    private static let dividerIdleTintOpacity: Double = 0.04
    private static let dividerBorderOpacity: Double = 0.18
    static let selectedServerDefaultsKey = "ConnToSrvrView.selectedServerID"
    static let focusedFieldDefaultsKey = "ConnToSrvrView.focusedField"

    // MARK: - Derived State

    var dialogBgColor: Color {
        let store = ColorThemeStore.shared
        if !store.hexDialogBackground.isEmpty,
            let color = Color(hex: store.hexDialogBackground)
        {
            return color
        }
        return store.activeTheme.dialogBackground
    }

    var clampedSidebarWidth: CGFloat {
        min(max(sidebarWidth, Layout.minSidebarWidth), Layout.maxSidebarWidth)
    }

    var dividerActive: Bool {
        isDividerHovered || isDividerDragging
    }

    var dividerTintOpacity: Double {
        dividerActive ? Self.dividerHoverTintOpacity : Self.dividerIdleTintOpacity
    }

    var dividerBorderStrokeOpacity: Double {
        dividerActive ? Self.dividerBorderOpacity : Self.dividerBorderOpacity * 0.7
    }

    var currentDraftConnectionAvailable: Bool {
        connectionManager.hasConnection(for: draft)
    }

    var canDisconnectCurrentDraft: Bool {
        currentDraftConnectionAvailable && !isConnecting
    }

    // MARK: - Body

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                sidebar
                    .frame(width: resolvedSidebarWidth(totalWidth: geometry.size.width))

                splitDivider(totalWidth: geometry.size.width)

                contentPane
                    .frame(minWidth: Layout.minContentWidth, maxWidth: .infinity)
            }
            .focusScope(focusNamespace)
            .keyboardFocusSection()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(
            minWidth: Layout.windowMinWidth,
            idealWidth: Layout.windowIdealWidth,
            minHeight: Layout.windowMinHeight,
            idealHeight: Layout.windowIdealHeight
        )
        .background { WindowMaterialBackground(tint: dialogBgColor) { dialogBgColor }.ignoresSafeArea() }
        .inAppNoticeHost(scope: .connectToServer)
        .alert(L10n.ConnectToServer.unsavedChangesTitle, isPresented: $showUnsavedChangesAlert) {
            Button { resolveUnsavedChanges(save: true) } label: { Text(L10n.ConnectToServer.saveChanges) }
            Button(role: .destructive) { resolveUnsavedChanges(save: false) } label: { Text(L10n.ConnectToServer.discardChanges) }
            Button(role: .cancel) { cancelUnsavedChanges() } label: { Text(L10n.Button.cancel) }
        } message: {
            Text(L10n.ConnectToServer.unsavedChangesMessage)
        }
        .onAppear(perform: handleAppear)
        .onDisappear(perform: handleDisappear)
        .onChange(of: selectedID) { _, newValue in
            persistSelectedID(newValue)
        }
        .onChange(of: focusedField) { _, newValue in
            persistFocusedField(newValue)
        }
        .onChange(of: password) { oldValue, newValue in
            guard oldValue.isEmpty, !newValue.isEmpty, draft.authType == .password else { return }
            keepPassword = true
            log.debug("[ConnToSrvr] password entered, keepPassword enabled for \(draft.displayName)")
        }
        .onChange(of: keepPassword) { _, newValue in
            log.debug("[ConnToSrvr] keepPassword changed to \(newValue) for \(draft.displayName)")
        }
        .onChange(of: draft.connectOnStart) { _, newValue in
            if newValue, draft.authType == .password { keepPassword = true }
            log.debug("[ConnToSrvr] connectOnStart changed to \(newValue) for \(draft.displayName)")
        }
        .onExitCommand {
            onDismiss?()
        }
    }
}
