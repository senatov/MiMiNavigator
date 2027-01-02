// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Rounded gradient progress card matching ProgressPanel appearance.

import AppKit
import QuartzCore

// MARK: - Gradient Progress Bar
@MainActor
final class GradientProgressBar: NSView {
    static let gradientColors: [NSColor] = [
        #colorLiteral(red: 0.24, green: 0.16, blue: 0.62, alpha: 1),
        #colorLiteral(red: 0.12, green: 0.38, blue: 0.92, alpha: 1),
        #colorLiteral(red: 0.02, green: 0.72, blue: 0.83, alpha: 1),
        #colorLiteral(red: 0.35, green: 0.90, blue: 0.49, alpha: 1),
    ]
    private let compact: Bool
    private let titleLabel = NSTextField(labelWithString: "Progress")
    private let detailLabel = NSTextField(labelWithString: "Estimating progress…")
    private let trackView = NSView()
    private let fillContainer = CALayer()
    private let fillGradient = CAGradientLayer()
    private let glossGradient = CAGradientLayer()
    private(set) var fraction: Double = 0
    private(set) var isIndeterminate = false
    private(set) var detailText = "Estimating progress…"
    private var indeterminateAnimationGeometry: CGSize?

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: compact ? 12 : 52)
    }

    override init(frame frameRect: NSRect) {
        compact = false
        super.init(frame: frameRect)
        setupViews()
    }

    init(frame frameRect: NSRect, compact: Bool) {
        self.compact = compact
        super.init(frame: frameRect)
        setupViews()
    }

    required init?(coder: NSCoder) {
        compact = false
        super.init(coder: coder)
        setupViews()
    }

    // MARK: - Setup
    private func setupViews() {
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.cornerRadius = 10
        layer?.borderWidth = 0.7
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = .systemFont(ofSize: 11.5, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        detailLabel.translatesAutoresizingMaskIntoConstraints = false
        detailLabel.font = .monospacedSystemFont(ofSize: 11, weight: .medium)
        detailLabel.alignment = .right
        detailLabel.lineBreakMode = .byTruncatingMiddle
        detailLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        trackView.translatesAutoresizingMaskIntoConstraints = false
        trackView.wantsLayer = true
        trackView.layer?.masksToBounds = true
        addSubview(titleLabel)
        addSubview(detailLabel)
        addSubview(trackView)
        if compact {
            titleLabel.isHidden = true
            detailLabel.isHidden = true
            NSLayoutConstraint.activate([
                trackView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
                trackView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
                trackView.topAnchor.constraint(equalTo: topAnchor, constant: 2),
                trackView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
            ])
        } else {
            NSLayoutConstraint.activate([
                titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
                titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 10),
                titleLabel.heightAnchor.constraint(equalToConstant: 16),
                detailLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
                detailLabel.topAnchor.constraint(equalTo: titleLabel.topAnchor),
                detailLabel.heightAnchor.constraint(equalTo: titleLabel.heightAnchor),
                detailLabel.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 8),
                trackView.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
                trackView.trailingAnchor.constraint(equalTo: detailLabel.trailingAnchor),
                trackView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
                trackView.heightAnchor.constraint(equalToConstant: 8),
                trackView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
            ])
        }
        configureLayers()
        setAccessibilityRole(NSAccessibility.Role(rawValue: "AXProgressIndicator"))
        setAccessibilityLabel(compact ? "Directory size calculation" : "Operation progress")
        setAccessibilityHelp(compact ? "Calculating recursive directory size" : "Progress, transferred bytes, total size, speed and remaining time")
        refreshAppearance()
        updateAccessibilityValue()
    }

    // MARK: - Layers
    private func configureLayers() {
        fillGradient.colors = Self.gradientColors.map(\.cgColor)
        fillGradient.locations = [0, 0.38, 0.72, 1]
        fillGradient.startPoint = CGPoint(x: 0, y: 0.5)
        fillGradient.endPoint = CGPoint(x: 1, y: 0.5)
        glossGradient.colors = [
            NSColor.white.withAlphaComponent(0.28).cgColor,
            NSColor.white.withAlphaComponent(0.06).cgColor,
            NSColor.clear.cgColor,
        ]
        glossGradient.locations = [0, 0.45, 1]
        glossGradient.startPoint = CGPoint(x: 0.5, y: 1)
        glossGradient.endPoint = CGPoint(x: 0.5, y: 0)
        fillContainer.masksToBounds = true
        fillContainer.addSublayer(fillGradient)
        fillContainer.addSublayer(glossGradient)
        trackView.layer?.addSublayer(fillContainer)
    }

    // MARK: - Appearance
    func refreshAppearance() {
        let appearance = ProgressPanelAppearance.shared
        layer?.backgroundColor = appearance.bgColor.withAlphaComponent(0.32).cgColor
        layer?.borderColor = appearance.borderColor.withAlphaComponent(0.72).cgColor
        titleLabel.textColor = appearance.titleColor
        detailLabel.textColor = appearance.statusColor
        trackView.layer?.backgroundColor = appearance.statusColor.withAlphaComponent(0.16).cgColor
    }

    // MARK: - Layout
    override func layout() {
        super.layout()
        trackView.layoutSubtreeIfNeeded()
        updateTrackGeometry()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refreshAppearance()
        updateTrackGeometry()
    }

    private func updateTrackGeometry() {
        let size = trackView.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        let radius = size.height / 2
        trackView.layer?.cornerRadius = radius
        fillContainer.cornerRadius = radius
        fillGradient.cornerRadius = radius
        glossGradient.cornerRadius = radius
        if isIndeterminate {
            let bandWidth = min(size.width, max(72, size.width * 0.34))
            fillContainer.bounds = CGRect(x: 0, y: 0, width: bandWidth, height: size.height)
            fillContainer.position = CGPoint(x: size.width / 2, y: size.height / 2)
            fillContainer.isHidden = false
            updateGradientFrames()
            startIndeterminateAnimation(trackWidth: size.width, bandWidth: bandWidth)
        } else {
            fillContainer.frame = CGRect(x: 0, y: 0, width: size.width * CGFloat(fraction), height: size.height)
            fillContainer.isHidden = fraction <= 0
            updateGradientFrames()
        }
    }

    private func updateGradientFrames() {
        fillGradient.frame = fillContainer.bounds
        glossGradient.frame = fillContainer.bounds
    }

    private func startIndeterminateAnimation(trackWidth: CGFloat, bandWidth: CGFloat) {
        let geometry = CGSize(width: trackWidth, height: bandWidth)
        if indeterminateAnimationGeometry == geometry, fillContainer.animation(forKey: "indeterminate") != nil { return }
        indeterminateAnimationGeometry = geometry
        fillContainer.removeAnimation(forKey: "indeterminate")
        let animation = CABasicAnimation(keyPath: "position.x")
        animation.fromValue = NSNumber(value: Float(-bandWidth / 2))
        animation.toValue = NSNumber(value: Float(trackWidth + bandWidth / 2))
        animation.duration = 1.5
        animation.repeatCount = .infinity
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        fillContainer.add(animation, forKey: "indeterminate")
    }

    // MARK: - Progress
    func setProgress(_ fraction: Double, detail: String) {
        fillContainer.removeAnimation(forKey: "indeterminate")
        indeterminateAnimationGeometry = nil
        isIndeterminate = false
        self.fraction = min(max(fraction, 0), 1)
        updateDetail(detail)
        updateTrackGeometry()
    }

    func setIndeterminate(_ detail: String = "Estimating progress…") {
        updateDetail(detail)
        guard !isIndeterminate else { return }
        isIndeterminate = true
        updateTrackGeometry()
    }

    func stopAnimating() {
        fillContainer.removeAnimation(forKey: "indeterminate")
        indeterminateAnimationGeometry = nil
        isIndeterminate = false
        updateTrackGeometry()
    }

    private func updateDetail(_ detail: String) {
        detailText = detail
        detailLabel.stringValue = detail
        updateAccessibilityValue()
    }

    private func updateAccessibilityValue() {
        setAccessibilityValue(detailText)
    }
}
