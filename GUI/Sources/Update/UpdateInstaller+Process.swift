import Foundation

extension UpdateInstaller {
    // MARK: - Run verification tools without pipe backpressure
    nonisolated static func run(
        _ executable: String, _ arguments: [String],
        includeErrorOutput: Bool = false, timeout: TimeInterval = 180
    ) throws -> Data {
        // Anonymous files accept simultaneous output and never wait for EOF from descendants.
        guard let out = tmpfile() else { throw POSIXError(.EIO) }
        defer { fclose(out) }
        guard let err = tmpfile() else { throw POSIXError(.EIO) }
        defer { fclose(err) }
        let output = FileHandle(fileDescriptor: fileno(out), closeOnDealloc: false)
        let errors = FileHandle(fileDescriptor: fileno(err), closeOnDealloc: false)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = errors
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        try process.run()
        guard finished.wait(timeout: .now() + timeout) == .success else {
            log.error("[Update] timed out executable=\(executable) pid=\(process.processIdentifier)")
            if process.isRunning { process.terminate() }
            if finished.wait(timeout: .now() + 2) == .timedOut, process.isRunning {
                kill(process.processIdentifier, SIGKILL)
                _ = finished.wait(timeout: .now() + 2)
            }
            throw POSIXError(.ETIMEDOUT)
        }
        try errors.seek(toOffset: 0)
        guard process.terminationStatus == 0 else {
            let diagnostic = try errors.read(upToCount: 65536) ?? Data()
            throw NSError(domain: "UpdateInstaller", code: Int(process.terminationStatus),
                          userInfo: [NSLocalizedDescriptionKey: String(decoding: diagnostic, as: UTF8.self)])
        }
        try output.seek(toOffset: 0)
        var data = try output.readToEnd() ?? Data()
        if includeErrorOutput { data.append(try errors.readToEnd() ?? Data()) }
        return data
    }
}
