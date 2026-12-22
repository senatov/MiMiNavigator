import Darwin
import Foundation

// MARK: - Helper Process Cleanup
enum HelperProcessCleanup {
    // Only direct CLI workers used by the app and its kits. The two zsh helpers
    // for relaunch and replacement must outlive the app, as must user documents.
    private static let workers: Set<String> = [
        "git", "xcode-select", "find", "mdfind", "lsof", "tmutil", "curl", "arp", "ping",
        "mount", "mount_smbfs", "umount", "diskutil", "smbutil", "gzip", "zip", "unzip",
        "tar", "bsdtar", "ditto", "rar", "unrar", "7z", "7zz", "7za", "7zzs", "ffmpeg",
        "ffprobe", "supergif", "supergif-encoder", "gifski", "cwebp", "img2webp", "mimi-rlottie-render", "hdiutil", "codesign", "spctl",
    ]

    // MARK: - Direct Child Identity
    struct Worker: Equatable {
        let pid: pid_t
        let started: UInt64
        let path: String

        // MARK: - Validate Parent and Executable
        init?(_ pid: pid_t) {
            guard pid > 1 else { return nil }
            var info = proc_bsdinfo()
            let size = Int32(MemoryLayout<proc_bsdinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size,
                  info.pbi_ppid == UInt32(getpid()) else { return nil }
            var buffer = [UInt8](repeating: 0, count: 4096)
            let count = proc_pidpath(pid, &buffer, UInt32(buffer.count))
            guard count > 0 else { return nil }
            path = String(decoding: buffer.prefix(Int(count)), as: UTF8.self)
            guard workers.contains(URL(fileURLWithPath: path).lastPathComponent) else { return nil }
            self.pid = pid
            started = info.pbi_start_tvsec * 1_000_000 + info.pbi_start_tvusec
        }
    }

    // MARK: - Enumerate App and Package Workers
    static func childPIDs() -> [pid_t] {
        let capacity = max(64, Int(proc_listchildpids(getpid(), nil, 0)))
        var ids = [pid_t](repeating: 0, count: capacity)
        let count = proc_listchildpids(getpid(), &ids, Int32(capacity * MemoryLayout<pid_t>.stride))
        return Array(ids.prefix(max(0, Int(count))))
    }

    // MARK: - Owned Workers Eligible for Shutdown
    static func active() -> [Worker] {
        childPIDs().compactMap(Worker.init)
    }

    // MARK: - Stop Remaining Helpers
    static func stop(_ children: [Worker]) async {
        guard !children.isEmpty else { return }
        for child in children where Worker(child.pid) == child {
            log.info("[Shutdown] stopping helper pid=\(child.pid) path=\(child.path)")
            kill(child.pid, SIGTERM)
        }
        for _ in 0..<10 {
            try? await Task.sleep(for: .milliseconds(40))
            if !children.contains(where: { Worker($0.pid) == $0 }) { return }
        }
        for child in children where Worker(child.pid) == child {
            log.warning("[Shutdown] helper ignored termination pid=\(child.pid)")
            kill(child.pid, SIGKILL)
        }
    }
}
