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
            if startupAccess == nil && !accessCheckDelayed {
                ProgressView("Checking disk and folder access…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onAppear { checkStartupAccess() }
                    .task {
                        // A file provider may stall. Finish checking in the background.
                        do { try await Task.sleep(for: .seconds(5)) } catch { return }
                        guard startupAccess == nil else { return }
                        accessCheckDelayed = true
                        log.warning("[StartupAccess] slow directory probe, continuing launch")
                    }
            } else {
                mainWindowContent
            }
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
            .onChange(of: scenePhase) {
                handleScenePhaseChange()
                if scenePhase == .active, pendingFolderCheck {
                    pendingFolderCheck = false
                    checkStartupAccess(foldersOnly: true)
                }
            }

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

    // MARK: - Check once per process before constructing the file panels
    private func checkStartupAccess(foldersOnly: Bool = false) {
        guard !checkingAccess, foldersOnly || startupAccess == nil else { return }
        #if DEBUG
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            startupAccess = StartupAccess(diskDenied: false, foldersDenied: false)
            return
        }
        #endif
        checkingAccess = true
        let tabs = StatePersistence.startupTabURLs()
        Task { @MainActor in
            let result = await Task.detached(priority: .userInitiated) {
                StartupAccess.check(home: FileManager.default.homeDirectoryForCurrentUser, tabs: tabs)
            }.value
            checkingAccess = false
            startupAccess = result
            log.info("[StartupAccess] diskDenied=\(result.diskDenied) foldersDenied=\(result.foldersDenied)")
            if result.diskDenied && !foldersOnly {
                pendingFolderCheck = result.foldersDenied
                SystemSettingsHelper.openFullDiskAccess()
            } else if result.foldersDenied {
                SystemSettingsHelper.openFilesAndFolders()
            }
        }
    }

    // MARK: - Permission Onboarding
    private func schedulePermissionOnboarding() {
        guard startupAccess?.diskDenied == false, startupAccess?.foldersDenied == false,
              AutomationPermissionOnboarding.needsOnboarding else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            showAutomationOnboarding = true
        }
    }

    // MARK: - GitHub Star Prompt

    private func scheduleGitHubStarPromptIfNeeded(after delay: TimeInterval = 2.5) {
        guard startupAccess?.diskDenied == false, startupAccess?.foldersDenied == false, !didScheduleGitHubStarPrompt, gitHubStarStore.shouldAutoPrompt else { return }
        didScheduleGitHubStarPrompt = true
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            if showToolBootstrap || showAutomationOnboarding {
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
