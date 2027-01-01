// ProgressBar3D.swift
// MiMiNavigator
//
// Description: System progress indicator (NSProgressIndicator) with a detail
//   caption underneath. Keeps the historical class name and API so the panel
//   code is unchanged; the custom glass/3D drawing (gradient, highlight,
//   monospaced shadowed label) was replaced with the native macOS control.

import AppKit

// MARK: - Progress Bar (system indicator)
@MainActor final class ProgressBar3D: NSView {
    private let indicator = NSProgressIndicator()
    private let detailLabel = NSTextField(labelWithString: "Estimating progress…")

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: 34)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupViews()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupViews()
    }

    // MARK: - Setup
    private func setupViews() {
        indicator.translatesAutoresizingMaskIntoConstraints = false
        indicator.style = .bar
        indicator.controlSize = .small
        indicator.minValue = 0
        indicator.maxValue = 100
        indicator.isIndeterminate = false
        indicator.doubleValue = 0
        detailLabel.translatesAutoresizingMaskIntoConstraints = false
        detailLabel.font = NSFont.systemFont(ofSize: 11)
        detailLabel.textColor = .secondaryLabelColor
        detailLabel.alignment = .center
        detailLabel.lineBreakMode = .byTruncatingMiddle
        addSubview(indicator)
        addSubview(detailLabel)
        NSLayoutConstraint.activate([
            indicator.leadingAnchor.constraint(equalTo: leadingAnchor),
            indicator.trailingAnchor.constraint(equalTo: trailingAnchor),
            indicator.topAnchor.constraint(equalTo: topAnchor),
            detailLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            detailLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            detailLabel.topAnchor.constraint(equalTo: indicator.bottomAnchor, constant: 2),
        ])
    }

    // MARK: - Progress
    func setProgress(_ fraction: Double, detail: String) {
        indicator.stopAnimation(nil)
        indicator.isIndeterminate = false
        indicator.doubleValue = min(max(fraction, 0), 1) * 100
        detailLabel.stringValue = detail
    }

    // MARK: - Indeterminate
    func setIndeterminate(_ detail: String = "Estimating progress…") {
        detailLabel.stringValue = detail
        indicator.isIndeterminate = true
        indicator.startAnimation(nil)
    }

    // MARK: - Stop Animation
    func stopAnimating() {
        indicator.stopAnimation(nil)
    }
}
