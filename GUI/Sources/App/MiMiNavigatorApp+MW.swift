//
//  MiMiNavigatorApp+MainWindow.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 05.04.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//

import SwiftUI

extension MiMiNavigatorApp {
    // MARK: -
    var body: some Scene {
        let defaultSize = WindowFrameRestorer.defaultFrame().size
        return WindowGroup(id: "main") {
            mainWindowContent
        }
        .defaultSize(width: defaultSize.width, height: defaultSize.height)
        .defaultPosition(.center)
        .windowToolbarStyle(.unified)
        .windowToolbarLabelStyle(fixed: .iconOnly)
        .commands {
            AppCommands(
                appState: appState,
                openMainWindow: { openWindow(id: "main") }
            )
            SettingsCommands()
        }
    }

    // MARK: - Main Window Content
    var mainWindowContent: some View {
        log.debug(#function)
        return DuoFilePanelView(isFinderSidebarVisible: $isFinderSidebarVisible)
            // MARK: - Environment
            .environment(appState)
            .environment(dragDropManager)

            // MARK: - Navigation & UI
            .navigationTitle("")
            .toolbar { appToolbarContent }
            .background { MainWindowTitlebarChrome() }
            .modifier(MainWindowMaterial())
            .inAppNoticeHost(scope: .main)
            .overlayPreferenceValue(NoticeHistoryButtonAnchor.self) { anchor in
                if let anchor {
                    GeometryReader { geometry in
                        NoticeHistoryButton()
                            .position(geometry[anchor])
                    }
                }
            }

            // MARK: - Context Menu
            .contextMenuDialogs(coordinator: cntMenuCoord, appState: appState)

            // MARK: - Lifecycle
            .onAppear { handleOnAppear() }
            .onChange(of: scenePhase) { handleScenePhaseChange() }

            .onChange(of: dragDropManager.pendingOperation?.id) {
                guard dragDropManager.pendingOperation != nil, !dragDropManager.showConfirmationDialog else { return }
                executePendingTransfer(.copy, historyOnly: true)
            }

            // MARK: - Sheets
            .sheet(isPresented: confirmationDialogBinding) {
                if let operation = dragDropManager.pendingOperation {
                    transferConfirmationDialog(for: operation)
                }
            }
            .sheet(isPresented: $showAutomationOnboarding) {
                AutomationPermissionOnboarding(isPresented: $showAutomationOnboarding)
            }
            .sheet(isPresented: $showFullDiskOnboarding) {
                FullDiskAccessOnboarding(isPresented: $showFullDiskOnboarding)
            }
            .sheet(isPresented: $showToolBootstrap) {
                InitialToolBootstrapView(bootstrap: toolBootstrap) {
                    showToolBootstrap = false
                    schedulePermissionOnboarding()
                    scheduleGitHubStarPromptIfNeeded()
                }
            }
            .sheet(isPresented: $showGitHubStarPrompt) {
                GitHubStarPromptView(isPresented: $showGitHubStarPrompt, store: gitHubStarStore)
            }
    }
    
    // MARK: - Bindings

    private var confirmationDialogBinding: Binding<Bool> {
        Binding(
            get: { dragDropManager.showConfirmationDialog },
            set: { presented in
                if !presented && dragDropManager.showConfirmationDialog {
                    executePendingTransfer(.abort)
                }
            }
        )
    }

    // MARK: - Lifecycle Helpers

    private func handleOnAppear() {
        handleMainWindowAppear()
        if InitialToolBootstrap.needsSetup {
            showToolBootstrap = true
            return
        }
        schedulePermissionOnboarding()
        scheduleGitHubStarPromptIfNeeded()
    }

    // MARK: - Permission Onboarding
    private func schedulePermissionOnboarding() {
        // full-disk access first — most critical for a file manager
        if FullDiskAccessOnboarding.needsOnboarding {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                showFullDiskOnboarding = true
            }
        } else if AutomationPermissionOnboarding.needsOnboarding {
            // automation only if disk access already granted
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                showAutomationOnboarding = true
            }
        }
    }

    // MARK: - GitHub Star Prompt

    private func scheduleGitHubStarPromptIfNeeded(after delay: TimeInterval = 2.5) {
        guard !didScheduleGitHubStarPrompt, gitHubStarStore.shouldAutoPrompt else { return }
        didScheduleGitHubStarPrompt = true
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            if showToolBootstrap || showFullDiskOnboarding || showAutomationOnboarding {
                didScheduleGitHubStarPrompt = false
                scheduleGitHubStarPromptIfNeeded(after: 1.5)
                return
            }
            guard !gitHubStarStore.isAcknowledged else { return }
            gitHubStarStore.recordPromptShown()
            showGitHubStarPrompt = true
        }
    }
}
