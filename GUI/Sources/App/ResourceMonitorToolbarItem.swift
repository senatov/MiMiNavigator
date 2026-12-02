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

// MARK: - Resource Monitor Model
@MainActor
@Observable
final class ResourceMonitorModel {
    static let shared = ResourceMonitorModel()
    private(set) var memoryHistory: [MemoryGraphSample] = []
    private(set) var threadHistory: [Double] = []
    private(set) var memoryLabel = "— MB"
    private(set) var compressedLabel = "0 MB"
    private(set) var threadLabel = "—"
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
        let threadCount = MemoryDiagnostics.captureThreadCount()
        guard threadCount > 0 else { return }
        threadLabel = "\(threadCount)"
        threadHistory = Array((threadHistory + [Double(threadCount)]).suffix(ResourceChartScale.capacity))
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
    let scale: ClosedRange<Double>
    @ViewBuilder let chart: () -> Chart

    // MARK: - Body
    var body: some View {
        HStack(spacing: compact ? 4 : 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: compact ? 8 : 9))
                    .tracking(0.7)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.system(size: compact ? 10 : 11, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(tint)
            }
            .fixedSize()
            HStack(spacing: 4) {
                chart()
                    .frame(maxWidth: .infinity)
                    .frame(height: compact ? 25 : 34)
                    .modifier(ResourceChartFrameStyle())
                if !compact {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(scale.upperBound, format: .number.precision(.fractionLength(0)))
                        Spacer(minLength: 0)
                        Text(scale.lowerBound, format: .number.precision(.fractionLength(0)))
                    }
                    .font(.system(size: 8))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(height: 32)
                }
            }
        }
        .padding(.horizontal, compact ? 5 : 8)
        .padding(.vertical, 4)
        .background { ResourceMonitorCardSurface() }
        .help(helpText)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(helpText)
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
