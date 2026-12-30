// ResourceMonitorToolbarItem.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Compact live toolbar graphs for application memory and thread usage.

import AppKit
import Observation
import SwiftUI

// MARK: - Memory Graph Sample
struct MemoryGraphSample {
    let footprint: Double
    let compressed: Double

    var uncompressed: Double { max(footprint - compressed, 0) }
}

// MARK: - Thread graph sample
struct ThreadGraphSample {
    let count: Double
    let wasDelayed: Bool
}

// MARK: - Resource Monitor Model
@MainActor
@Observable
final class ResourceMonitorModel {
    static let shared = ResourceMonitorModel()
    private(set) var memoryHistory: [MemoryGraphSample] = []
    private(set) var threadHistory: [ThreadGraphSample] = []
    private(set) var memoryLabel = "— MB"
    private(set) var compressedLabel = "0 MB"
    private(set) var threadLabel = "—"
    private var lastDelayCount = 0
    private var memoryTimer: Timer?
    private var threadTimer: Timer?
    private var activeMemoryInterval: TimeInterval?
    private var activeThreadInterval: TimeInterval?

    private init() {}

    // MARK: - Configure Independent Samplers
    func configure(memoryInterval: TimeInterval?, threadInterval: TimeInterval?) {
        if memoryInterval != activeMemoryInterval {
            memoryTimer?.invalidate()
            memoryTimer = nil
            activeMemoryInterval = memoryInterval
            if let memoryInterval {
                sampleMemory()
                let timer = Timer(timeInterval: memoryInterval, target: self, selector: #selector(sampleMemory), userInfo: nil, repeats: true)
                timer.tolerance = min(memoryInterval * 0.15, 1)
                RunLoop.main.add(timer, forMode: .common)
                memoryTimer = timer
            }
        }
        if threadInterval != activeThreadInterval {
            threadTimer?.invalidate()
            threadTimer = nil
            activeThreadInterval = threadInterval
            if let threadInterval {
                lastDelayCount = ResponsivenessDiagnostics.shared.reportedDelayCount
                sampleThreads()
                let timer = Timer(timeInterval: threadInterval, target: self, selector: #selector(sampleThreads), userInfo: nil, repeats: true)
                timer.tolerance = min(threadInterval * 0.15, 1)
                RunLoop.main.add(timer, forMode: .common)
                threadTimer = timer
            }
        }
    }

    // MARK: - Sample Memory
    @objc private func sampleMemory() {
        let activity = DiagnosticActivity.shared.begin("mem:sample")
        defer { DiagnosticActivity.shared.end(activity, outcome: "done") }
        let memory = MemoryDiagnostics.captureMemory()
        guard memory.footprintBytes > 0 else { return }
        memoryLabel = MemoryDiagnostics.wholeMemoryLabel(bytes: memory.footprintBytes)
        let compressedBytes = min(memory.compressedBytes, memory.footprintBytes)
        compressedLabel = compressedBytes == 0 ? "0 MB" : MemoryDiagnostics.wholeMemoryLabel(bytes: compressedBytes)
        let sample = MemoryGraphSample(
            footprint: Double(memory.footprintBytes) / 1_048_576,
            compressed: Double(compressedBytes) / 1_048_576
        )
        memoryHistory = Array((memoryHistory + [sample]).suffix(ResourceChartScale.capacity))
    }

    // MARK: - Sample Threads
    @objc private func sampleThreads() {
        let activity = DiagnosticActivity.shared.begin("mem:threads")
        defer { DiagnosticActivity.shared.end(activity, outcome: "done") }
        let threadCount = MemoryDiagnostics.captureThreadCount()
        guard threadCount > 0 else { return }
        threadLabel = "\(threadCount)"
        let delayCount = ResponsivenessDiagnostics.shared.reportedDelayCount
        let sample = ThreadGraphSample(count: Double(threadCount), wasDelayed: delayCount != lastDelayCount)
        lastDelayCount = delayCount
        threadHistory = Array((threadHistory + [sample]).suffix(ResourceChartScale.capacity))
    }

    // MARK: - Stop Samplers
    func stop() {
        memoryTimer?.invalidate()
        threadTimer?.invalidate()
        memoryTimer = nil
        threadTimer = nil
        activeMemoryInterval = nil
        activeThreadInterval = nil
    }
}

// MARK: - Resource Monitor Card
struct ResourceMonitorCard<Chart: View>: View {
    let title: String
    let value: String
    let tint: Color
    let helpText: String
    let compact: Bool
    let appearance: ResourceGraphPreferences
    let scale: ClosedRange<Double>
    var detail: String? = nil
    var detailTint: Color = .secondary
    let showDiagnostics: () -> Void
    @ViewBuilder let chart: () -> Chart
    private var valueSize: Double { (appearance.valueSize ?? 26) * (compact ? 20.0 / 26 : 1) }
    private var captionSize: Double { (appearance.captionSize ?? 10) - (compact ? 1 : 0) }
    private var valueTint: Color { appearance.valueColorHex.flatMap { Color(hex: $0) } ?? .primary }
    private var captionTint: Color? { appearance.captionColorHex.flatMap { Color(hex: $0) } }

    // MARK: - Body
    var body: some View {
        Button(action: showDiagnostics) {
            cardContent.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(helpText + " · Show advanced diagnostics")
        .accessibilityLabel("Show advanced diagnostics for \(title)")
        .accessibilityValue(value)
    }

    private var cardContent: some View {
        chart()
            .frame(maxWidth: .infinity)
            .frame(height: max(compact ? 42 : 48, valueSize + captionSize + 8))
            .overlay(alignment: .leading) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.system(size: captionSize, weight: .medium))
                        .foregroundStyle((captionTint ?? tint).opacity(0.80))
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(value)
                            .font(.system(size: valueSize, weight: .light, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(valueTint.opacity(0.66))
                        if let detail {
                            Text(detail)
                                .font(.system(size: captionSize + (compact ? 0 : 1), weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(detailTint.opacity(0.88))
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                }
                .padding(.leading, 8)
                .padding(.trailing, compact ? 5 : 28)
                .allowsHitTesting(false)
            }
            .overlay(alignment: .trailing) {
                if !compact {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(scale.upperBound, format: .number.precision(.fractionLength(0)))
                        Spacer(minLength: 0)
                        Text(scale.lowerBound, format: .number.precision(.fractionLength(0)))
                    }
                    .font(.system(size: captionSize - 2))
                    .monospacedDigit()
                    .foregroundStyle((captionTint ?? .primary).opacity(0.60))
                    .padding(.vertical, 3)
                    .padding(.trailing, 5)
                    .allowsHitTesting(false)
                }
            }
            .modifier(ResourceChartFrameStyle())
            .padding(3)
            .background { ResourceMonitorCardSurface() }
    }
}


// MARK: - Resource Monitor Card Surface
private struct ResourceMonitorCardSurface: View {
    @AppStorage("button.borderColor") private var borderHex = ""
    @AppStorage("button.borderWidth") private var borderWidth = 0.5
    @AppStorage("button.cornerRadius") private var cornerRadius = 6.0
    @AppStorage("button.shadowColor") private var shadowHex = ""
    @AppStorage("button.shadowRadius") private var shadowRadius = 1.0
    @AppStorage("button.shadowY") private var shadowY = 1.5

    // MARK: - Body
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        shape
            .fill(
                LinearGradient(
                    colors: [Color(nsColor: .controlBackgroundColor), Color(nsColor: .windowBackgroundColor)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .shadow(color: (Color(hex: shadowHex) ?? .black).opacity(0.20), radius: shadowRadius + 1.25, y: shadowY + 0.5)
            .overlay {
                shape.strokeBorder((Color(hex: borderHex) ?? .black).opacity(0.34), lineWidth: borderWidth + 0.5)
            }
            .allowsHitTesting(false)
    }
}
