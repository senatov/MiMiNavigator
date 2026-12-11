// FindFilesResultsTableStyle.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.

import AppKit
import SwiftUI

// MARK: - Results Autofit
struct FindFilesResultsAutofit: NSViewRepresentable {
    let widths: [String: CGFloat]
    let revision: Int

    func makeNSView(context _: Context) -> FindFilesAutofitProbe {
        FindFilesAutofitProbe()
    }

    func updateNSView(_ view: FindFilesAutofitProbe, context _: Context) {
        view.requestFit(widths: widths, revision: revision)
    }
}

// MARK: - Results Autofit Probe
final class FindFilesAutofitProbe: NSView {
    private var requestedWidths: [String: CGFloat] = [:]
    private var revision = 0
    private var appliedRevision = 0

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        fitWhenReady()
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
