// AIExplanationPresenter.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Standalone panel that shows an AI explanation of an error
//   diagnostic. Opens immediately in a loading state, then fills in the
//   answer or the failure. Pattern follows DiagnosticReportPresenter.

import AppKit
import SwiftUI

// MARK: - AI Explanation State

@MainActor
@Observable
final class AIExplanationState {
    enum Phase {
        case loading
        case ready(String)
        case failed(String)
    }

    private(set) var phase: Phase = .loading
    let diagnostic: String

    init(diagnostic: String) {
        self.diagnostic = diagnostic
    }

    // MARK: - Resolution

    func resolve(_ result: Result<String, Error>) {
        switch result {
        case .success(let text): phase = .ready(text)
        case .failure(let error): phase = .failed(error.localizedDescription)
        }
    }
}

// MARK: - AI Explanation Presenter

@MainActor
final class AIExplanationPresenter: NSObject, NSWindowDelegate {
    static let shared = AIExplanationPresenter()
    private var panel: NSPanel?
    private var state: AIExplanationState?
    private var task: Task<Void, Never>?
    private override init() {}

    // MARK: - Explain

    /// Opens the panel and requests an explanation for the diagnostic text.
    func explain(title: String, diagnostic: String) {
        task?.cancel()
        WindowReplacement.close(panel)
        let state = AIExplanationState(diagnostic: diagnostic)
        self.state = state
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 480),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        panel.contentView = NSHostingView(rootView: AIExplanationView(
            title: title,
            state: state,
            onClose: { [weak self] in self?.panel?.close() }
        ))
        panel.title = title
        panel.minSize = NSSize(width: 480, height: 320)
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        WindowPresentationPolicy.apply(.standalone, to: panel)
        AuxiliaryWindowFramePolicy.restoreOrCenter(
            panel,
            autosaveName: "MiMiNavigator.AIExplanationWindow",
            designedSize: NSSize(width: 640, height: 480)
        )
        WindowPresentationPolicy.presentStandalone(panel)
        self.panel = panel
        task = Task { [weak self] in
            let result: Result<String, Error>
            do {
                result = .success(try await AIExplainer.explain(diagnostic: diagnostic))
            } catch {
                result = .failure(error)
            }
            guard !Task.isCancelled else { return }
            await MainActor.run { state.resolve(result) }
            self?.task = nil
        }
    }

    // MARK: - Close

    func windowWillClose(_ notification: Notification) {
        task?.cancel()
        task = nil
        panel?.contentView = nil
        panel = nil
        state = nil
    }
}

// MARK: - AI Explanation View

private struct AIExplanationView: View {
    let title: String
    @Bindable var state: AIExplanationState
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.title3.weight(.semibold))
            content
            HStack(spacing: 10) {
                if case .ready(let text) = state.phase {
                    DownToolbarButtonView(title: L10n.Button.copy, systemImage: "doc.on.clipboard", iconTint: .blue) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text, forType: .string)
                    }
                }
                if case .failed = state.phase {
                    DownToolbarButtonView(title: L10n.AIAssistant.openSettings, systemImage: "gearshape", iconTint: .blue) {
                        SettingsCoordinator.shared.openOnSection(.ai)
                    }
                }
                Spacer()
                DownToolbarButtonView(title: L10n.Button.close, systemImage: "xmark", action: onClose)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(minWidth: 480, minHeight: 320)
    }

    // MARK: - Phase Content

    @ViewBuilder
    private var content: some View {
        switch state.phase {
        case .loading:
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.small)
                Text(L10n.AIAssistant.contacting)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .ready(let text):
            ScrollView {
                Text(text)
                    .font(.system(size: 13))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.quaternary) }
        case .failed(let message):
            VStack(alignment: .leading, spacing: 8) {
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Text(L10n.AIAssistant.failedHint)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
