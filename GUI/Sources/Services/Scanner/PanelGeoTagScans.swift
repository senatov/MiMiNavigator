import Darwin
import FileModelKit
import Foundation
import ScannerKit

// MARK: - Panel GPS scan lifetime
@MainActor
final class PanelGeoTagScans {
    // MARK: - Immutable metadata snapshot
    struct Candidate: Equatable, Sendable {
        let path: String
        let url: URL
        let modified: Date?
    }
    // MARK: - Pending panel request
    private struct Request {
        let directory: String
        let files: [Candidate]
        let operation: BlockOperation
    }
    private var pending: [FavPanelSide: Request] = [:]
    private let queue = OperationQueue()
    private let read: @Sendable (URL) -> Bool
    // MARK: - Keep synchronous ImageIO off the cooperative executor
    init(read: @escaping @Sendable (URL) -> Bool = { GeoTagScanner.hasGPS(at: $0) }) {
        self.read = read
        queue.qualityOfService = .utility
        queue.maxConcurrentOperationCount = 1
    }
    // MARK: - Coalesce refreshes and supersede obsolete scans
    func replace(_ files: [Candidate], side: FavPanelSide, directory: String,
                 publish: @escaping @MainActor (Set<String>) -> Void) {
        if let current = pending[side] {
            if current.directory == directory && current.files == files { return }
            current.operation.cancel()
            pending[side] = nil
            log.debug("[GeoTag] cancelled side=\(side)")
        }
        guard !files.isEmpty else { return }
        let operation = BlockOperation()
        pending[side] = Request(directory: directory, files: files, operation: operation)
        log.debug("[GeoTag] queued side=\(side) files=\(files.count)")
        operation.addExecutionBlock { [weak self, weak operation, read] in
            guard let operation else { return }
            var tagged = Set<String>()
            var skipped = 0
            for file in files {
                guard !operation.isCancelled else { return }
                guard Self.isLocalRegularFile(file.url) else {
                    skipped += 1
                    continue
                }
                if autoreleasepool(invoking: { read(file.url) }) { tagged.insert(file.path) }
            }
            Task { @MainActor [weak self, tagged, skipped] in
                guard let self, self.pending[side]?.operation === operation else { return }
                self.pending[side] = nil
                log.debug("[GeoTag] finished side=\(side) tagged=\(tagged.count) skipped=\(skipped)")
                if !tagged.isEmpty { publish(tagged) }
            }
        }
        queue.addOperation(operation)
    }
    // MARK: - Never request cloud downloads for background badges
    nonisolated private static func isLocalRegularFile(_ url: URL) -> Bool {
        var info = stat()
        return url.isFileURL && lstat(url.path, &info) == 0
            && (info.st_mode & S_IFMT) == S_IFREG
            && (info.st_flags & UInt32(SF_DATALESS)) == 0
    }
}
