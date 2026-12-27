import Foundation

// MARK: - Timed Operation Trace
struct OperationTrace {
    private let id: UUID
    private let name: String
    private let includeMemory: Bool
    private let start = ContinuousClock.now

    // MARK: - Begin
    init(_ name: String, includeMemory: Bool = false) {
        self.includeMemory = includeMemory
        self.name = name
        id = DiagnosticActivity.shared.begin(name)
        log.debug("[OperationTrace] begin id=\(id.uuidString.prefix(8)) phase=\(name)\(memory)")
    }

    // MARK: - Complete
    func finish(_ result: String = "end") {
        let elapsed = start.duration(to: .now)
        DiagnosticActivity.shared.end(id, outcome: result)
        log.debug("[OperationTrace] end id=\(id.uuidString.prefix(8)) phase=\(name) result=\(result) elapsed=\(elapsed)\(memory)")
    }

    // MARK: - Connection Boundary Memory
    private var memory: String {
        guard includeMemory else { return "" }
        let snapshot = MemoryDiagnostics.capture()
        return " footprintMB=\(snapshot.footprintBytes / 1_048_576) residentMB=\(snapshot.residentBytes / 1_048_576) threads=\(snapshot.threadCount)"
    }
}
