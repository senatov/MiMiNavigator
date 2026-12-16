import SwiftUI

// MARK: - HistoryCommands
struct HistoryCommands: View {
    private let history = OperationHistory.shared
    var body: some View {
        if let title = history.undo.last?.title {
            Button(contextTitle: "Undo " + title, systemImage: "arrow.uturn.backward") { history.perform(redoing: false) }.disabled(history.busy)
        }
        if let title = history.redo.last?.title {
            Button(contextTitle: "Redo " + title, systemImage: "arrow.uturn.forward") { history.perform(redoing: true) }.disabled(history.busy)
        }
    }
}

// MARK: - OperationHistory
@MainActor @Observable final class OperationHistory {
    static let shared = OperationHistory()

    // MARK: - Record
    struct Record {
        let id = UUID()
        let title: String
        let followsShelf: Bool
        let paths: [Step]
        let refresh: () -> Void
    }

    // MARK: - Step
    struct Step {
        let source: URL
        let destination: URL?
        let identity: FileIdentity?
        var available: Bool {
            guard let identity, FileIdentity(source) == identity else { return false }
            return destination.map { FileIdentity($0) == nil } ?? true
        }
        init(_ url: URL, _ target: URL?) {
            source = url
            destination = target
            identity = FileIdentity(url)
        }
    }

    // MARK: - FileIdentity
    nonisolated struct FileIdentity: Equatable {
        let device: dev_t
        let inode: ino_t
        init?(_ url: URL) {
            var info = stat()
            guard lstat(url.path, &info) == 0 else { return nil }
            device = info.st_dev
            inode = info.st_ino
        }
    }

    private(set) var undo: [Record] = []
    private(set) var redo: [Record] = []
    private(set) var busy = false

    // MARK: - Register
    func register(_ name: String, _ steps: [Step], followsShelf: Bool = true, refresh: @escaping () -> Void) -> FileOperationOutcomePresenter.UndoOperation? {
        guard !steps.isEmpty else { return nil }
        let title = name + (steps.count == 1 ? " “\(steps[0].source.lastPathComponent)”" : " \(steps.count) Items")
        let record = Record(title: title, followsShelf: followsShelf, paths: steps, refresh: refresh)
        redo.removeAll()
        undo.append(record)
        if undo.count > 30 { undo.removeFirst() }
        let id = record.id
        return .init(isAvailable: { self.undo.last?.id == id && !self.busy }, action: {
            if self.undo.last?.id == id { self.perform(redoing: false) }
        })
    }

    // MARK: - Perform
    func perform(redoing: Bool) {
        guard !busy, let record = redoing ? redo.last : undo.last else { return }
        if let blocked = record.paths.first(where: { !$0.available }) {
            ErrorAlertService.show(title: record.title, message: "The item changed or the destination is occupied. No files moved.\n" + blocked.source.path)
            return
        }
        if redoing { redo.removeLast() } else { undo.removeLast() }
        busy = true
        let previous = undo.last?.id
        Task {
            defer { busy = false }
            var reversed: [Step] = []
            do {
                for step in record.paths {
                    guard let identity = step.identity, FileIdentity(step.source) == identity else {
                        throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: step.source.path])
                    }
                    if let target = step.destination {
                        guard FileIdentity(target) == nil else { throw CocoaError(.fileWriteFileExists, userInfo: [NSFilePathErrorKey: target.path]) }
                        let source = step.source
                        try await Task.detached(priority: .userInitiated) {
                            try FileManager.default.moveItem(at: source, to: target)
                        }.value
                        reversed.append(Step(target, step.source))
                    } else if let trash = try await FileRecycleService.recycle(step.source) {
                        reversed.append(Step(trash, step.source))
                    }
                }
            } catch {
                ErrorAlertService.show(title: record.title, message: "Completed \(reversed.count) of \(record.paths.count). \(error.localizedDescription)")
            }
            if record.followsShelf {
                FileShelf.shared.relocate(reversed.compactMap { step in step.destination.map { ($0, step.source) } })
            }
            record.refresh()
            guard !reversed.isEmpty, previous == undo.last?.id else { return }
            let inverse = Record(title: record.title, followsShelf: record.followsShelf, paths: reversed.reversed(), refresh: record.refresh)
            if redoing { undo.append(inverse) } else { redo.append(inverse) }
        }
    }
}
