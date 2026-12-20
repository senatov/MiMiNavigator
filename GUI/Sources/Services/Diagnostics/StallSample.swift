import Foundation

// MARK: - StallSample
/// Only the responsiveness queue schedules samples. Never block its recovery probes.
enum StallSample {
    // MARK: - Sample this process only
    static func capture(incident: String) {
        let pid = getpid()
        DispatchQueue.global(qos: .utility).async {
            do {
                let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                let directory = base.appendingPathComponent("MiMiNavigator/Logs/Stalls", isDirectory: true)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
                let target = directory.appendingPathComponent("stall-\(UUID().uuidString).txt")
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/sample")
                process.arguments = [String(pid), "1", "10", "-mayDie", "-file", target.path]
                process.standardInput = FileHandle.nullDevice
                process.standardOutput = FileHandle.nullDevice
                process.standardError = FileHandle.nullDevice
                process.terminationHandler = { finished in
                    guard finished.terminationStatus == 0, FileManager.default.fileExists(atPath: target.path) else {
                        try? FileManager.default.removeItem(at: target)
                        log.warning("[Responsiveness] sample unavailable incident=\(incident) status=\(finished.terminationStatus)")
                        return
                    }
                    log.info("[Responsiveness] sample saved incident=\(incident) pid=\(pid) file=\(target.lastPathComponent)")
                    do { try prune(directory) } catch { log.warning("[Responsiveness] sample rotation failed: \(error)") }
                }
                try process.run()
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 30) {
                    if process.isRunning { process.terminate() }
                }
            } catch {
                log.warning("[Responsiveness] sample failed incident=\(incident): \(error)")
            }
        }
    }

    // MARK: - Keep only the three newest reports in this account
    static func prune(_ directory: URL) throws {
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey])
        let reports = try files.compactMap { url -> (URL, Date)? in
            guard url.pathExtension == "txt", url.lastPathComponent.hasPrefix("stall-"),
                  UUID(uuidString: String(url.deletingPathExtension().lastPathComponent.dropFirst(6))) != nil else { return nil }
            let values = try url.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey])
            guard values.isRegularFile == true, let date = values.contentModificationDate else { return nil }
            return (url, date)
        }
        for (url, _) in reports.sorted(by: { $0.1 > $1.1 }).dropFirst(3) {
            try FileManager.default.removeItem(at: url)
        }
    }
}
