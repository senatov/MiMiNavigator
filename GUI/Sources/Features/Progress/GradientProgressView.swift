import AppKit
import SwiftUI

// MARK: - Gradient Progress View
@MainActor
struct GradientProgressView: NSViewRepresentable {
    enum State: Equatable {
        case indeterminate(detail: String)
        case determinate(fraction: Double, detail: String)
    }

    let state: State
    let compact: Bool

    init(_ state: State, compact: Bool = false) {
        self.state = state
        self.compact = compact
    }

    func makeNSView(context _: Context) -> GradientProgressBar {
        GradientProgressBar(frame: .zero, compact: compact)
    }

    func updateNSView(_ bar: GradientProgressBar, context _: Context) {
        bar.refreshAppearance()
        switch state {
        case .indeterminate(let detail):
            guard !bar.isIndeterminate || bar.detailText != detail else { return }
            bar.setIndeterminate(detail)
        case .determinate(let fraction, let detail):
            guard bar.isIndeterminate || bar.fraction != fraction || bar.detailText != detail else { return }
            bar.setProgress(fraction, detail: detail)
        }
    }

    static func dismantleNSView(_ bar: GradientProgressBar, context _: Context) {
        bar.stopAnimating()
    }
}
