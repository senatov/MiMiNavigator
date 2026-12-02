import SwiftUI

// MARK: - Bottom Resource Monitor Layout
struct BottomResourceMonitorLayout<Actions: View>: View {
    @State private var model = ResourceMonitorModel.shared
    @State private var toolbar = ToolbarStore.shared
    @State private var preferences = UserPreferences.shared
    @ViewBuilder let actions: () -> Actions

    private var memoryInterval: Double? {
        toolbar.visibleIDs.contains(.memory) ? preferences.snapshot.toolbarMemoryGraphInterval ?? 5 : nil
    }

    private var threadsInterval: Double? {
        toolbar.visibleIDs.contains(.threads) ? preferences.snapshot.toolbarThreadsGraphInterval ?? 10 : nil
    }

    // MARK: - Body
    var body: some View {
        Group {
            if memoryInterval != nil || threadsInterval != nil {
                ViewThatFits(in: .horizontal) {
                    inlineLayout(cardWidth: 218, compact: false)
                    inlineLayout(cardWidth: 126, compact: true)
                    VStack(spacing: 8) {
                        actions()
                        HStack(spacing: 8) {
                            memoryCard(compact: false).frame(width: 218)
                            Spacer(minLength: 0)
                            threadsCard(compact: false).frame(width: 218)
                        }
                    }
                }
            } else {
                actions()
            }
        }
        .onAppear(perform: configureSamplers)
        .onChange(of: memoryInterval) { _, _ in configureSamplers() }
        .onChange(of: threadsInterval) { _, _ in configureSamplers() }
    }

    // MARK: - Inline Layout
    private func inlineLayout(cardWidth: CGFloat, compact: Bool) -> some View {
        HStack(spacing: 9) {
            memoryCard(compact: compact).frame(width: cardWidth)
            Spacer(minLength: 0)
            actions().fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 0)
            threadsCard(compact: compact).frame(width: cardWidth)
        }
    }

    // MARK: - Memory Card
    @ViewBuilder
    private func memoryCard(compact: Bool) -> some View {
        if memoryInterval != nil {
            ResourceMonitorCard(
                title: "MEMORY",
                value: model.memoryLabel,
                tint: ResourceChartDrawing.footprint,
                helpText: "MiMiNavigator memory footprint \(model.memoryLabel), compressed \(model.compressedLabel)",
                compact: compact,
                scale: 0...ResourceChartScale.memoryCeiling(model.memoryHistory)
            ) {
                MemoryResourceChart(samples: model.memoryHistory)
            }
        } else {
            Color.clear.frame(height: 0).allowsHitTesting(false)
        }
    }

    // MARK: - Threads Card
    @ViewBuilder
    private func threadsCard(compact: Bool) -> some View {
        if threadsInterval != nil {
            ResourceMonitorCard(
                title: "THREADS",
                value: model.threadLabel,
                tint: ResourceChartDrawing.threads,
                helpText: "MiMiNavigator threads \(model.threadLabel)",
                compact: compact,
                scale: ResourceChartScale.threadBounds(model.threadHistory)
            ) {
                ThreadResourceChart(values: model.threadHistory)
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
