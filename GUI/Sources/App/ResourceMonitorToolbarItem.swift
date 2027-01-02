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
    var detail: String? = nil
    var detailTint: Color = .secondary
    let showDiagnostics: () -> Void
    @ViewBuilder let chart: () -> Chart
    private var valueSize: Double { appearance.valueSize ?? (compact ? 10 : 11) }
    private var captionSize: Double { appearance.captionSize ?? (compact ? 7 : 8) }
    private var valueTint: Color { appearance.valueColorHex.flatMap { Color(hex: $0) } ?? .primary }
    private var captionTint: Color? { appearance.captionColorHex.flatMap { Color(hex: $0) } }

    // MARK: - Body
    var body: some View {
        Button(action: showDiagnostics) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(title)
                        .textCase(.uppercase)
                        .tracking(0.35)
                        .font(.system(size: captionSize, weight: .regular))
                        .foregroundStyle(captionTint ?? tint)
                    Spacer(minLength: 2)
                    Text(value)
                        .font(.system(size: valueSize, weight: .light))
                        .monospacedDigit()
                        .foregroundStyle(valueTint)
                    if let detail {
                        Text(detail)
                            .font(.system(size: captionSize, weight: .regular))
                            .monospacedDigit()
                            .foregroundStyle(detailTint)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                chart()
                    .frame(maxWidth: .infinity)
                    .frame(height: compact ? 20 : 24)
                    .clipped()
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 3)
            .contentShape(Rectangle())
            .background { ResourceMonitorCardSurface() }
        }
        .buttonStyle(.plain)
        .help(helpText + " · Show advanced diagnostics")
        .accessibilityLabel("Show advanced diagnostics for \(title)")
        .accessibilityValue(value)
    }
}

// MARK: - Resource Monitor Card Surface
private struct ResourceMonitorCardSurface: View {
    // MARK: - Body
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        shape
            .fill(.ultraThinMaterial)
            .overlay {
                shape.strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5)
            }
            .shadow(color: Color.black.opacity(0.08), radius: 2, y: 0.5)
            .allowsHitTesting(false)
    }
}
