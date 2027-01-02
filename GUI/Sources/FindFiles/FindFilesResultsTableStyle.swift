// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.

import AppKit
import SwiftUI

// MARK: - Results Autofit
struct FindFilesResultsAutofit: NSViewRepresentable {
    let widths: [String: CGFloat]
    let revision: Int
    let onWindowFocusChange: (Bool) -> Void

    init(
        widths: [String: CGFloat],
        revision: Int,
        onWindowFocusChange: @escaping (Bool) -> Void = { _ in }
    ) {
        self.widths = widths
        self.revision = revision
        self.onWindowFocusChange = onWindowFocusChange
    }

    func makeNSView(context _: Context) -> FindFilesAutofitProbe {
        let view = FindFilesAutofitProbe()
        view.onWindowFocusChange = onWindowFocusChange
        return view
    }

    func updateNSView(_ view: FindFilesAutofitProbe, context _: Context) {
        view.onWindowFocusChange = onWindowFocusChange
        view.requestFit(widths: widths, revision: revision)
    }
}

// MARK: - Results Autofit Probe
final class FindFilesAutofitProbe: NSView {
    var onWindowFocusChange: (Bool) -> Void = { _ in }
    private var requestedWidths: [String: CGFloat] = [:]
    private var revision = 0
    private var appliedRevision = 0
    private weak var observedWindow: NSWindow?
    private var lastReportedFocus: Bool?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observeWindow()
        fitWhenReady()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Window Focus
    private func observeWindow() {
        guard observedWindow !== window else {
            scheduleFocusReport()
            return
        }
        NotificationCenter.default.removeObserver(self)
        observedWindow = window
        lastReportedFocus = nil
        guard let window else { return }
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(activationDidChange), name: NSWindow.didBecomeKeyNotification, object: window)
        center.addObserver(self, selector: #selector(activationDidChange), name: NSWindow.didResignKeyNotification, object: window)
        center.addObserver(self, selector: #selector(activationDidChange), name: NSApplication.didBecomeActiveNotification, object: NSApp)
        center.addObserver(self, selector: #selector(activationDidChange), name: NSApplication.didResignActiveNotification, object: NSApp)
        scheduleFocusReport()
    }

    @objc private func activationDidChange(_: Notification) {
        scheduleFocusReport()
    }

    private func scheduleFocusReport() {
        DispatchQueue.main.async { [weak self] in
            self?.reportWindowFocus()
        }
    }

    private func reportWindowFocus() {
        guard let window else { return }
        let isKey = window.isKeyWindow && NSApp.isActive
        guard lastReportedFocus != isKey else { return }
        lastReportedFocus = isKey
        onWindowFocusChange(isKey)
    }

    // MARK: - Request Fit After Layout
    func requestFit(widths: [String: CGFloat], revision: Int) {
        guard self.revision != revision else { return }
        self.revision = revision
        requestedWidths = widths
        fitWhenReady()
    }

    // MARK: - Apply Explicit Column Fit
    private func fitWhenReady(attempts: Int = 8) {
        guard window != nil, revision != appliedRevision else { return }
        let revision = self.revision
        DispatchQueue.main.async { [weak self] in
            guard let self, self.revision == revision, self.appliedRevision != revision,
                  let content = self.window?.contentView else { return }
            let probeRect = self.convert(self.bounds, to: nil)
            let table = self.tables(in: content).max {
                self.overlap(with: $0, probeRect: probeRect) < self.overlap(with: $1, probeRect: probeRect)
            }
            guard let table, self.overlap(with: table, probeRect: probeRect) > 0 else {
                if attempts > 1 { self.fitWhenReady(attempts: attempts - 1) }
                return
            }
            self.appliedRevision = revision
            FindFilesResultsColumnFit.apply(to: table, widths: self.requestedWidths)
        }
    }

    // MARK: - Find Visible Table
    private func tables(in view: NSView) -> [NSTableView] {
        if let table = view as? NSTableView { return [table] }
        return view.subviews.flatMap { tables(in: $0) }
    }

    // MARK: - Measure Intersection
    private func overlap(with table: NSTableView, probeRect: NSRect) -> CGFloat {
        let intersection = probeRect.intersection(table.convert(table.bounds, to: nil))
        return intersection.isNull ? 0 : intersection.width * intersection.height
    }
}
