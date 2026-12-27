import Foundation
import Synchronization

// MARK: - Main queue responsiveness
/// State belongs to the private serial queue; no AppKit access occurs off the main thread.
final class ResponsivenessDiagnostics: @unchecked Sendable {
    static let shared = ResponsivenessDiagnostics()
    private let queue = DispatchQueue(label: "MiMiNavigator.Responsiveness", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var pendingSince: UInt64?
    private var lastSample: UInt64?
    private var lastUpdate: UInt64 = 0
    private var lastTick: UInt64 = 0
    private var intervalStart: UInt64 = 0
    private var worstLatency: UInt64 = 0
    private var responses = 0
    private var warned = false
    private var incident = ""
    private let delayCount = Mutex(0)

    var reportedDelayCount: Int { delayCount.withLock { $0 } }
    private var generation = UUID()

    // MARK: - Start
    func start() {
        queue.async {
            guard self.timer == nil else { return }
            self.generation = UUID()
            self.lastTick = 0
            self.intervalStart = DispatchTime.now().uptimeNanoseconds
            self.worstLatency = 0
            self.responses = 0
            self.warned = false
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now(), repeating: .milliseconds(250), leeway: .milliseconds(20))
            timer.setEventHandler { [weak monitor = self] in monitor?.tick() }
            self.timer = timer
            timer.resume()
        }
    }

    // MARK: - Stop
    func stop() {
        queue.async {
            self.timer?.cancel()
            self.timer = nil
            self.pendingSince = nil
            self.generation = UUID()
        }
    }

    // MARK: - Ping main queue
    private func tick() {
        let now = DispatchTime.now().uptimeNanoseconds
        if lastTick > 0 && now - lastTick > 1_000_000_000 {
            let gap = String(format: "%.3f", Double(now - lastTick) / 1e9)
            log.info("[Responsiveness] monitor-gap seconds=\(gap) \(MainLoopDiagnostics.snapshot()) \(DiagnosticActivity.shared.snapshot())")
        }
        lastTick = now
        if let pendingSince {
            guard now - pendingSince >= 750_000_000 else { return }
            if warned, now - lastUpdate >= 5_000_000_000 {
                lastUpdate = now
                log.warning("[Responsiveness] still-delayed incident=\(incident) elapsedMs=\((now - pendingSince) / 1_000_000) \(MainLoopDiagnostics.snapshot()) \(DiagnosticActivity.shared.snapshot())")
            }
            if !warned {
                warned = true
                lastUpdate = now
                incident = String(UUID().uuidString.prefix(8))
                delayCount.withLock { $0 &+= 1 }
                let memory = MemoryDiagnostics.capture()
                let delay = String(format: "%.3f", Double(now - pendingSince) / 1e9)
                log.warning("[Responsiveness] main-queue-delayed incident=\(incident) seconds=\(delay) pid=\(ProcessInfo.processInfo.processIdentifier) threads=\(memory.threadCount) footprintMB=\(memory.footprintBytes / 1_048_576) \(MainLoopDiagnostics.snapshot()) \(DiagnosticActivity.shared.snapshot())")
                if lastSample.map({ now - $0 >= 15_000_000_000 }) ?? true {
                    lastSample = now
                    StallSample.capture(incident: incident)
                } else {
                    log.info("[Responsiveness] sample skipped incident=\(incident) reason=cooldown")
                }
            }
            return
        }
        pendingSince = now
        let currentGeneration = generation
        DispatchQueue.main.async {
            let acknowledged = DispatchTime.now().uptimeNanoseconds
            self.queue.async {
                guard self.generation == currentGeneration else { return }
                guard let started = self.pendingSince else { return }
                self.recordLatency(acknowledged - started, at: acknowledged)
                if self.warned || acknowledged - started >= 250_000_000 {
                    let delay = String(format: "%.3f", Double(acknowledged - started) / 1e9)
                    if !self.warned { self.incident = String(UUID().uuidString.prefix(8)) }
                    log.warning("[Responsiveness] main-queue-recovered incident=\(self.incident) seconds=\(delay) \(DiagnosticActivity.shared.snapshot())")
                }
                self.pendingSince = nil
                self.warned = false
            }
        }
    }

    // MARK: - Periodic Evidence Even When No Threshold Is Crossed
    private func recordLatency(_ latency: UInt64, at time: UInt64) {
        responses += 1
        worstLatency = max(worstLatency, latency)
        guard time - intervalStart >= 60_000_000_000 else { return }
        log.info("[Responsiveness] probes=\(responses) worstMs=\(worstLatency / 1_000_000) intervalSeconds=\((time - intervalStart) / 1_000_000_000)")
        intervalStart = time
        responses = 0
        worstLatency = 0
    }
}
