import AppKit
import FileModelKit
import IOKit.ps

// MARK: - Adaptive Inference and Aggregate Diagnostics
@MainActor
enum AIWorkload {
    static var pressure = false
    static var running = false
    static var lastRun = "No inference in this session."
    static var measurements: [String: String] = [:]
    static var growth = Set<String>()

    // MARK: - Inference Admission
    static func allowed(background: Bool) -> Bool {
        let info = ProcessInfo.processInfo
        guard !pressure, info.thermalState == .nominal, !info.isLowPowerModeEnabled else { return false }
        if !background { return true }
        guard !NSApp.isActive else { return false }
        if let source = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let type = IOPSGetProvidingPowerSourceType(source)?.takeUnretainedValue() {
            return type as String == kIOPSACPowerValue
        }
        return false
    }

    // MARK: - Stop Owned Work When Resources Change
    static func classify(_ provider: any LocalAIProvider, instructions: String, input: String, background: Bool) async throws -> Bool? {
        guard !running, allowed(background: background) else { return nil }
        running = true
        let start = ProcessInfo.processInfo.systemUptime
        let initial = Int64(MemoryDiagnostics.captureMemory().footprintBytes)
        var outcome = "Cancelled or unavailable"
        defer {
            running = false
            let delta = (Int64(MemoryDiagnostics.captureMemory().footprintBytes) - initial) / 1_048_576
            let elapsed = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
            lastRun = "\(outcome) · \(elapsed) ms · app footprint change \(delta) MiB"
        }
        let result = try await withThrowingTaskGroup(of: Bool?.self) { group in
            group.addTask { try await provider.classify(instructions: instructions, input: input) }
            group.addTask {
                for _ in 0..<120 {
                    try await Task.sleep(for: .milliseconds(500))
                    if !(await allowed(background: background)) { return nil }
                }
                return nil
            }
            defer { group.cancelAll() }
            return try await group.next() ?? nil
        }
        try Task.checkCancellation()
        if result != nil { outcome = "Completed" }
        return result
    }

    // MARK: - Compare Counts Around User Operations
    struct Sample {
        let footprint: Int64
        let rows: Int
    }

    // MARK: - Capture Footprint Synchronously Without Delaying Navigation
    static func begin(_ name: String) -> () -> Void {
        let initial = Int64(MemoryDiagnostics.captureMemory().footprintBytes)
        let baseline = Task { await sample() }
        return {
            Task {
                let rows = await baseline.value.rows
                try? await Task.sleep(for: .seconds(1))
                await finish(name, from: Sample(footprint: initial, rows: rows))
            }
        }
    }

    static func sample() async -> Sample {
        let footprint = Int64(MemoryDiagnostics.captureMemory().footprintBytes)
        let left = await FileCache.shared.getLeftFiles().count
        let right = await FileCache.shared.getRightFiles().count
        return Sample(footprint: footprint, rows: left + right)
    }

    static func finish(_ name: String, from before: Sample) async {
        let after = await sample()
        let delta = (after.footprint - before.footprint) / 1_048_576
        measurements[name] = "\(name) · \(before.footprint / 1_048_576) → \(after.footprint / 1_048_576) MiB · cached panel rows \(before.rows) → \(after.rows)"
        if delta >= 64 && after.rows <= before.rows { growth.insert(name) } else { growth.remove(name) }
    }
}
