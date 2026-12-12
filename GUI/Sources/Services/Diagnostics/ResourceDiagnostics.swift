import Darwin
import FileModelKit
import Foundation

// MARK: - Process CPU Sample
struct ProcessCPUSample {
    let elapsed: Double
    let consumed: Double

    // MARK: - Capture User and Kernel Time
    static func capture() -> Self? {
        var usage = rusage()
        guard getrusage(RUSAGE_SELF, &usage) == 0 else { return nil }
        let seconds = Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec)
        let micros = Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec)
        return Self(elapsed: ProcessInfo.processInfo.systemUptime, consumed: seconds + micros / 1_000_000)
    }

    // MARK: - CPU Usage in Percent of One Core
    func percent(since previous: Self?) -> Double? {
        guard let previous, elapsed > previous.elapsed, consumed >= previous.consumed else { return nil }
        return 100 * (consumed - previous.consumed) / (elapsed - previous.elapsed)
    }
}

// MARK: - Live Resource Diagnostics
struct ResourceDiagnostics {
    let memory = MemoryDiagnostics.captureMemory()
    let threads = MemoryDiagnostics.captureThreadCount()
    let cpu = ProcessCPUSample.capture()
    let children: [String]
    let scans: Int
    let watchers: Int
    let cachedLeft: Int
    let cachedRight: Int

    // MARK: - Collect Without Launching External Tools
    @concurrent
    static func read(scanner: DualDirectoryScanner) async -> Self {
        let children = HelperProcessCleanup.childPIDs().map { pid in
            var buffer = [UInt8](repeating: 0, count: 256)
            let length = proc_name(pid, &buffer, UInt32(buffer.count))
            let name = String(decoding: buffer.prefix(max(0, Int(length))), as: UTF8.self)
            return "\(name) (\(pid))"
        }.sorted()
        let activity = await scanner.diagnosticActivity()
        let left = await FileCache.shared.getLeftFiles().count
        let right = await FileCache.shared.getRightFiles().count
        return Self(children: children, scans: activity.scans, watchers: activity.watchers, cachedLeft: left, cachedRight: right)
    }
}

extension DualDirectoryScanner {
    // MARK: - Current Scan and Watcher Counts
    func diagnosticActivity() -> (scans: Int, watchers: Int) {
        (scanInProgress.values.filter { $0 }.count, activeWatcherID.count)
    }
}
