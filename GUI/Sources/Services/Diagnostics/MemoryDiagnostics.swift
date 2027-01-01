// MemoryDiagnostics.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Low-overhead memory checkpoints and sustained-growth detection.

import CoreGraphics
import AppKit
import Darwin
import Foundation

// MARK: - Memory Snapshot
struct MemorySnapshot: Sendable {
    let residentBytes: UInt64
    let footprintBytes: UInt64
    let threadCount: Int
}

// MARK: - Memory Diagnostics
@MainActor
final class MemoryDiagnostics {
    static let shared = MemoryDiagnostics()
    private var timer: Timer?
    private var memoryPressureSource: (any DispatchSourceMemoryPressure)?
    private var isTrimmingCaches = false
    private var recentFootprints: [UInt64] = []
    private var lastSnapshot: MemorySnapshot?
    private var lastIdleTrimAt: ContinuousClock.Instant?
    private let sampleLimit = 8
    private let growthWarningBytes: UInt64 = 64 * 1_024 * 1_024
    private let spikeWarningBytes: UInt64 = 256 * 1_024 * 1_024
    private let highFootprintBytes: UInt64 = 512 * 1_024 * 1_024
    private let idleTrimDelay: TimeInterval = 60
    private let idleTrimInterval: Duration = .seconds(300)

    private init() {}

    // MARK: - Monitoring
    func start() {
        guard timer == nil else { return }
        MainLoopDiagnostics.shared.start()
        ResponsivenessDiagnostics.shared.start()
        MenuTrackingDiagnostics.shared.start()
        #if DEBUG
        WindowLifetimeDiagnostics.shared.start()
        #endif
        checkpoint("application.start")
        let timer = Timer(timeInterval: 60, target: self, selector: #selector(periodicCheckpoint), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        let source = DispatchSource.makeMemoryPressureSource(eventMask: [.normal, .warning, .critical], queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let events = self?.memoryPressureSource?.data else { return }
                AIWorkload.pressure = !events.intersection([.warning, .critical]).isEmpty
                if AIWorkload.pressure {
                    let activity = DiagnosticActivity.shared.begin("mem:pressure")
                    self?.trimCaches(checkpoint: "pressure.trimmed")
                    DiagnosticActivity.shared.end(activity, outcome: "done")
                }
            }
        }
        memoryPressureSource = source
        source.activate()
    }

    func stop() {
        ResponsivenessDiagnostics.shared.stop()
        MainLoopDiagnostics.shared.stop()
        MenuTrackingDiagnostics.shared.stop()
        #if DEBUG
        WindowLifetimeDiagnostics.shared.stop()
        #endif
        timer?.invalidate()
        timer = nil
        memoryPressureSource?.cancel()
        memoryPressureSource = nil
    }

    // MARK: - Checkpoint
    func checkpoint(_ name: String) {
        let snapshot = Self.capture()
        let resident = Self.megabytes(snapshot.residentBytes)
        let footprint = Self.megabytes(snapshot.footprintBytes)
        let delta = lastSnapshot.map { Int64(snapshot.footprintBytes) - Int64($0.footprintBytes) } ?? 0
        let windows = NSApp.windows
        #if DEBUG
        WindowLifetimeDiagnostics.shared.recordHiddenWindows(windows)
        #endif
        let visible = windows.filter(\.isVisible).count
        let hidden = windows.filter { !$0.isVisible && $0.contentView != nil }.count
        log.info("[Memory] checkpoint=\(name) resident=\(resident)MB footprint=\(footprint)MB delta=\(Self.signedMegabytes(delta))MB windows=\(windows.count) visible=\(visible) hiddenWithContent=\(hidden) mediaPhase=\(MediaConversionService.shared.phase)")
        if delta >= Int64(spikeWarningBytes)
            || (snapshot.footprintBytes >= highFootprintBytes && lastSnapshot?.footprintBytes ?? 0 < highFootprintBytes)
        {
            log.warning(
                "[Memory] high allocation spike checkpoint=\(name) footprint=\(footprint)MB "
                    + "delta=\(Self.signedMegabytes(delta))MB; inspect active directory scans and previews"
            )
        }
        lastSnapshot = snapshot
        if name == "idle.periodic" { recordTrend(snapshot.footprintBytes, checkpoint: name) }
    }

    @objc private func periodicCheckpoint() {
        let activity = DiagnosticActivity.shared.begin("mem:periodic")
        checkpoint("idle.periodic")
        trimCachesIfIdle()
        DiagnosticActivity.shared.end(activity, outcome: "done")
    }

    // CoreGraphics defines kCGAnyInputEventType as (CGEventType)(~0). Swift omits the macro.
    nonisolated static let anyInputEvent = CGEventType(rawValue: UInt32.max)

    // MARK: - Idle Trimming
    private func trimCachesIfIdle() {
        guard !isTrimmingCaches else { return }
        // User-input idle does not mean the app is idle: a long copy runs for
        // minutes without keyboard/mouse events. Never trim mid-operation.
        guard FileOpProgress.activeOperationCount == 0 else { return }
        let now = ContinuousClock.now
        if let lastIdleTrimAt, now - lastIdleTrimAt < idleTrimInterval { return }
        guard let inputType = Self.anyInputEvent else { return }
        let idleSeconds = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: inputType)
        guard idleSeconds.isFinite, idleSeconds >= idleTrimDelay else { return }
        lastIdleTrimAt = now
        trimCaches(checkpoint: "idle.trimmed", idleSeconds: idleSeconds)
    }

    // MARK: - Release Rebuildable Caches
    func trimCaches(checkpoint name: String, idleSeconds: TimeInterval? = nil) {
        guard !isTrimmingCaches else {
            log.info("[CacheTrim] skipped reason=busy checkpoint=\(name)")
            return
        }
        isTrimmingCaches = true
        let activity = DiagnosticActivity.shared.begin("trim:\(name)")
        let started = DispatchTime.now().uptimeNanoseconds
        let before = Self.captureMemory().footprintBytes
        let idle = idleSeconds.map { String(format: "%.1f", $0) } ?? "na"
        log.info("[CacheTrim] begin checkpoint=\(name) idleSeconds=\(idle) footprintMB=\(Self.megabytes(before))")
        ColumnAutoFitMeasurer.clearCache()
        SmartIconService.clearMemoryCache()
        EncryptedArchiveCheck.clearMemoryCache()
        let syncMs = (DispatchTime.now().uptimeNanoseconds - started) / 1_000_000
        Task {
            defer { isTrimmingCaches = false }
            await DirectoryContentCache.shared.clearAll()
            await DirectorySizeService.shared.releaseMemoryCache()
            await Task.detached(priority: .utility) {
                _ = malloc_zone_pressure_relief(nil, 0)
            }.value
            let elapsed = (DispatchTime.now().uptimeNanoseconds - started) / 1_000_000
            let delta = Int64(Self.captureMemory().footprintBytes) - Int64(before)
            DiagnosticActivity.shared.end(activity, outcome: "done")
            log.info("[CacheTrim] end checkpoint=\(name) syncMs=\(syncMs) elapsedMs=\(elapsed) deltaMB=\(Self.signedMegabytes(delta))")
            checkpoint(name)
        }
    }

    // MARK: - Trend Detection
    private func recordTrend(_ footprint: UInt64, checkpoint: String) {
        recentFootprints.append(footprint)
        if recentFootprints.count > sampleLimit { recentFootprints.removeFirst() }
        guard recentFootprints.count == sampleLimit,
            let first = recentFootprints.first,
            let last = recentFootprints.last
        else { return }
        let tolerance: UInt64 = 2 * 1_024 * 1_024
        let sustained = zip(recentFootprints, recentFootprints.dropFirst())
            .allSatisfy {
                previous, next in next + tolerance >= previous
            }
        guard sustained, last > first, last - first >= growthWarningBytes else { return }
        log.warning(
            "[Memory] possible sustained growth checkpoint=\(checkpoint) samples=\(sampleLimit) "
                + "increase=\(Self.megabytes(last - first))MB trendMB=\(recentFootprints.map(Self.megabytes)); capture an Instruments Allocations trace"
        )
    }

    // MARK: - Metrics
    nonisolated static func capture() -> MemorySnapshot {
        let memory = captureMemory()
        return MemorySnapshot(residentBytes: memory.residentBytes, footprintBytes: memory.footprintBytes, threadCount: captureThreadCount())
    }

    nonisolated static func captureMemory() -> (residentBytes: UInt64, footprintBytes: UInt64, compressedBytes: UInt64) {
        var basicInfo = mach_task_basic_info()
        var basicCount = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let basicResult = withUnsafeMutablePointer(to: &basicInfo) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(basicCount)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &basicCount)
            }
        }
        var vmInfo = task_vm_info_data_t()
        var vmCount = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let vmResult = withUnsafeMutablePointer(to: &vmInfo) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(vmCount)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &vmCount)
            }
        }
        let resident = basicResult == KERN_SUCCESS ? UInt64(basicInfo.resident_size) : 0
        let footprint = vmResult == KERN_SUCCESS ? UInt64(vmInfo.phys_footprint) : resident
        let compressed = vmResult == KERN_SUCCESS ? UInt64(vmInfo.compressed) : 0
        return (resident, footprint, compressed)
    }

    nonisolated static func captureThreadCount() -> Int {
        var processInfo = proc_taskinfo()
        let processInfoSize = Int32(MemoryLayout<proc_taskinfo>.size)
        let processInfoResult = proc_pidinfo(getpid(), PROC_PIDTASKINFO, 0, &processInfo, processInfoSize)
        return processInfoResult == processInfoSize ? Int(processInfo.pti_threadnum) : 0
    }

    nonisolated static func wholeMemoryLabel(bytes: UInt64) -> String {
        if bytes >= 1_024 * 1_024 { return "\(megabytes(bytes)) MB" }
        return "\(max(1, Int((bytes + 1_023) / 1_024))) KB"
    }

    nonisolated private static func megabytes(_ bytes: UInt64) -> Int {
        Int((bytes + 524_288) / 1_048_576)
    }

    nonisolated private static func signedMegabytes(_ bytes: Int64) -> Int {
        Int(bytes / 1_048_576)
    }
}
