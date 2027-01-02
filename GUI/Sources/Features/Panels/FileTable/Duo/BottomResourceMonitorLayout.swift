import SwiftUI

// MARK: - Bottom Resource Monitor Layout
struct BottomResourceMonitorLayout<Actions: View>: View {
    @Environment(AppState.self) private var appState
    @State private var showsDiagnostics = false
    @State private var diagnosticsAnchor = UnitPoint.topLeading
    @State private var model = ResourceMonitorModel.shared
    @State private var preferences = UserPreferences.shared
    @ViewBuilder let actions: () -> Actions

    private var memoryInterval: Double? {
        guard preferences.snapshot.resourceGraphsEnabled != false, preferences.memoryGraphEnabled else { return nil }
        return ResourceGraphPreferences.samplingInterval(preferences.snapshot.toolbarMemoryGraphInterval ?? 5)
    }

    private var threadsInterval: Double? {
        guard preferences.snapshot.resourceGraphsEnabled != false, preferences.threadsGraphEnabled else { return nil }
        return ResourceGraphPreferences.samplingInterval(preferences.snapshot.toolbarThreadsGraphInterval ?? 10)
    }

    // MARK: - Body
    var body: some View {
        Group {
            if memoryInterval != nil || threadsInterval != nil {
                ViewThatFits(in: .horizontal) {
                    inlineLayout(minCardWidth: 126, maxCardWidth: 218, compact: false)
                    inlineLayout(minCardWidth: 72, maxCardWidth: 126, compact: true)
                    actionsOnlyLayout
                }
            } else {
                actions()
            }
        }
        .popover(isPresented: $showsDiagnostics, attachmentAnchor: .point(diagnosticsAnchor), arrowEdge: .bottom) {
            AdvancedDiagnosticsView(appState: appState)
        }
        .onAppear(perform: configureSamplers)
        .onChange(of: memoryInterval) { _, _ in configureSamplers() }
        .onChange(of: threadsInterval) { _, _ in configureSamplers() }
    }

    // MARK: - Inline Layout
    private func inlineLayout(minCardWidth: CGFloat, maxCardWidth: CGFloat, compact: Bool) -> some View {
        HStack(spacing: 9) {
            memoryCard(compact: compact).frame(minWidth: minCardWidth, maxWidth: maxCardWidth)
            Spacer(minLength: 0)
            actions().fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 0)
            threadsCard(compact: compact).frame(minWidth: minCardWidth, maxWidth: maxCardWidth)
        }
    }

    // MARK: - Actions Only Layout
    private var actionsOnlyLayout: some View {
        HStack(spacing: 9) {
            Spacer(minLength: 0)
            actions().fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 0)
        }
    }

    // MARK: - Memory Card
    @ViewBuilder
    private func memoryCard(compact: Bool) -> some View {
        if memoryInterval != nil {
            let tint = preferences.snapshot.memoryGraphColorHex.flatMap { Color(hex: $0) } ?? ResourceChartDrawing.footprint
            let appearance = preferences.snapshot.memoryGraphAppearance ?? ResourceGraphPreferences()
            ResourceMonitorCard(
                title: "RAM",
                value: model.memoryLabel,
                tint: tint,
                helpText: "MiMiNavigator used RAM \(model.memoryLabel), compressed \(model.compressedLabel)",
                compact: compact,
                appearance: appearance,
                detail: model.memoryHistory.last.map { $0.compressed > 0 } == true ? "↓ \(model.compressedLabel)" : nil,
                detailTint: ResourceChartDrawing.compressed,
                showDiagnostics: {
                    diagnosticsAnchor = UnitPoint(x: 0.08, y: 0)
                    showsDiagnostics = true
                }
            ) {
                MemoryResourceChart(samples: model.memoryHistory, tint: tint,
                                    lineTint: appearance.lineColorHex.flatMap { Color(hex: $0) } ?? tint)
            }
        } else {
            Color.clear.frame(height: 0).allowsHitTesting(false)
        }
    }

    // MARK: - Threads Card
    @ViewBuilder
    private func threadsCard(compact: Bool) -> some View {
        if threadsInterval != nil {
            let tint = preferences.snapshot.threadsGraphColorHex.flatMap { Color(hex: $0) } ?? ResourceChartDrawing.threads
            let appearance = preferences.snapshot.threadsGraphAppearance ?? ResourceGraphPreferences()
            let delayed = model.threadHistory.last?.wasDelayed == true
            ResourceMonitorCard(
                title: "Threads",
                value: model.threadLabel,
                tint: tint,
                helpText: "MiMiNavigator threads \(model.threadLabel)" + (delayed ? ", main queue delay detected" : ""),
                compact: compact,
                appearance: appearance,
                detail: delayed ? "Stall" : nil,
                detailTint: ResourceChartDrawing.delayed,
                showDiagnostics: {
                    diagnosticsAnchor = UnitPoint(x: 0.92, y: 0)
                    showsDiagnostics = true
                }
            ) {
                ThreadResourceChart(samples: model.threadHistory, tint: tint,
                                    lineTint: appearance.lineColorHex.flatMap { Color(hex: $0) } ?? tint)
            }
        } else {
            Color.clear.frame(height: 0).allowsHitTesting(false)
        }
    }

    // MARK: - Configure Samplers
    private func configureSamplers() {
        model.configure(memoryInterval: memoryInterval, threadInterval: threadsInterval)
    }
}
