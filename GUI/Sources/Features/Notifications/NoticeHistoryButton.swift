import SwiftUI

// MARK: - Notice History Button Anchor
enum NoticeHistoryButtonAnchor: PreferenceKey {
    static let defaultValue: Anchor<CGPoint>? = nil

    static func reduce(value: inout Anchor<CGPoint>?, nextValue: () -> Anchor<CGPoint>?) {
        value = nextValue() ?? value
    }
}

// MARK: - Notice History Button
struct NoticeHistoryButton: View {
    static let size: CGFloat = 21
    @State private var center = InAppNoticeCenter.shared
    @State private var isRivetPulsing = false
    @State private var isRivetHovered = false

    // MARK: - Body
    var body: some View {
        Button(action: toggleHistory) {
            GlossyNoticeRivet(color: center.historyRivetTint, isPulsing: isRivetPulsing, isHovered: isRivetHovered)
                .frame(width: 20, height: 20)
                .scaleEffect(isRivetPulsing ? 1.16 : isRivetHovered ? 1.10 : 1)
        }
        .buttonStyle(.plain)
        .frame(width: Self.size, height: Self.size)
        .contentShape(Circle())
        .onHover { isRivetHovered = $0 }
        .animation(.easeOut(duration: 0.16), value: isRivetHovered)
        .zIndex(10)
        .help(center.isHistoryVisible ? "Hide recent messages" : "Show recent messages")
        .accessibilityLabel(center.isHistoryVisible ? "Hide recent messages" : "Show recent messages")
        .task(id: center.historyRivetPulse) {
            guard center.historyRivetPulse > 0 else { return }
            withAnimation(.spring(response: 0.28, dampingFraction: 0.58)) { isRivetPulsing = true }
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) { isRivetPulsing = false }
        }
    }

    // MARK: - Toggle History

    private func toggleHistory() {
        center.toggleHistory()
        log.info("[NoticeHistory] rivet clicked visible=\(center.isHistoryVisible)")
    }
}

// MARK: - Glossy Notice Rivet
private struct GlossyNoticeRivet: View {
    let color: Color
    let isPulsing: Bool
    let isHovered: Bool

    // MARK: - Body
    var body: some View {
        ZStack {
            Circle()
                .fill(
                    AngularGradient(
                        colors: [
                            Color(#colorLiteral(red: 0.96, green: 0.97, blue: 0.98, alpha: 1)),
                            Color(#colorLiteral(red: 0.70, green: 0.73, blue: 0.76, alpha: 1)),
                            Color(#colorLiteral(red: 0.98, green: 0.98, blue: 0.99, alpha: 1)),
                            Color(#colorLiteral(red: 0.53, green: 0.57, blue: 0.61, alpha: 1)),
                            Color(#colorLiteral(red: 0.91, green: 0.93, blue: 0.95, alpha: 1)),
                            Color(#colorLiteral(red: 0.96, green: 0.97, blue: 0.98, alpha: 1)),
                        ],
                        center: .center
                    )
                )
            Circle()
                .strokeBorder(
                    LinearGradient(colors: [.white, .gray], startPoint: .top, endPoint: .bottom),
                    lineWidth: 0.65
                )
            Circle()
                .strokeBorder(.white, lineWidth: 0.5)
                .padding(1.35)
            Circle()
                .fill(
                    RadialGradient(
                        colors: isPulsing
                            ? [color, color]
                            : [
                                Color(#colorLiteral(red: 1, green: 0.96, blue: 0.48, alpha: 1)),
                                Color(#colorLiteral(red: 1, green: 0.925, blue: 0.267, alpha: 1)),
                                Color(#colorLiteral(red: 1, green: 0.78, blue: 0.055, alpha: 1)),
                            ],
                        center: .init(x: 0.35, y: 0.2),
                        startRadius: 0,
                        endRadius: 14
                    )
                )
                .padding(2.45)
                .brightness(isHovered ? 0.12 : 0)
            Circle()
                .strokeBorder(.black.opacity(0.44), lineWidth: 0.65)
                .padding(2.45)
            Ellipse()
                .fill(LinearGradient(colors: [.white.opacity(0.78), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom))
                .frame(width: 9, height: 4)
                .offset(y: -4.1)
        }
        .shadow(color: isPulsing ? color.opacity(0.38) : .black.opacity(0.24), radius: isPulsing ? 3.5 : 1.6, y: 1)
    }
}
