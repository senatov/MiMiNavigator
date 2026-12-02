import FileModelKit
import Foundation

// MARK: - Remote Upload Undo
@MainActor
enum RemoteUploadUndo {
    // MARK: - Capture Newly Created Items
    static func capture(createdPaths: Set<String>, provider: SFTPFileProvider) async -> [[RemoteFileItem]] {
        let roots = createdPaths.sorted().filter { path in
            !createdPaths.contains((path as NSString).deletingLastPathComponent)
        }
        var snapshots: [[RemoteFileItem]] = []
        for root in roots {
            guard let snapshot = try? await provider.uploadUndoSnapshot(at: root),
                  snapshot.allSatisfy({ createdPaths.contains($0.path) }) else { continue }
            snapshots.append(snapshot)
        }
        return snapshots
    }

    // MARK: - Make
    static func make(
        snapshots: [[RemoteFileItem]],
        destination: URL,
        refresh: @escaping () async -> Void
    ) -> FileOperationOutcomePresenter.UndoOperation? {
        guard !snapshots.isEmpty else { return nil }
        return .init(
            isAvailable: {
                RemoteConnectionManager.shared.connection(for: destination)?.provider is SFTPFileProvider
            },
            action: {
                Task {
                    guard let provider = RemoteConnectionManager.shared.connection(for: destination)?.provider as? SFTPFileProvider else { return }
                    do {
                        for snapshot in snapshots {
                            guard let root = snapshot.first else { continue }
                            guard try await provider.uploadUndoSnapshot(at: root.path) == snapshot else {
                                throw RemoteProviderError.downloadFailed("The remote copy has changed: \(root.path)")
                            }
                        }
                        for snapshot in snapshots {
                            for entry in snapshot.reversed() {
                                try await provider.removeUploadedEntry(entry)
                            }
                        }
                    } catch {
                        InAppNoticeCenter.shared.showError(title: "Undo Failed", message: error.localizedDescription)
                    }
                    await refresh()
                }
            }
        )
    }
}
