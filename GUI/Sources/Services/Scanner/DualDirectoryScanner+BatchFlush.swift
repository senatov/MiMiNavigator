// DualDirectoryScanner+BatchFlush.swift
// MiMiNavigator
//
// Description: Periodic incremental flush of FSEvents patches accumulated during
//   a batch mutation, so long file operations show visible progress in the panels
//   without full-rescan thrash. Patches needing a full rescan stay queued for the
//   consolidated forced refresh at endBatchMutation.

import FileModelKit
import Foundation

// MARK: - Batch Mutation Flush
extension DualDirectoryScanner {
    /// Applies queued incremental patches while a batch mutation is running.
    /// Full-rescan patches and sides with an active scan stay queued for the
    /// consolidated refresh at endBatchMutation.
    func flushPendingPatchesDuringBatchMutation() async {
        guard batchMutationDepth > 0 else { return }
        for side in [FavPanelSide.left, .right] {
            guard let pending = pendingPatches.removeValue(forKey: side) else { continue }
            if scanInProgress[side] == true || pending.patch.needsFullRescan {
                pendingPatches[side] = pending
                continue
            }
            log.debug("[FSEvents] flushing queued patch during batch mutation for \(side)")
            await applyIncrementalPatch(pending.patch, for: side, watcherID: pending.watcher)
        }
    }

    // MARK: - Flush Timer
    /// Starts the periodic flush; called when the batch mutation depth rises to 1.
    func startBatchFlushTimer() {
        batchFlushTask?.cancel()
        batchFlushTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled, let self else { return }
                await self.flushPendingPatchesDuringBatchMutation()
            }
        }
    }

    /// Stops the periodic flush; called when the batch mutation depth returns to 0.
    func stopBatchFlushTimer() {
        batchFlushTask?.cancel()
        batchFlushTask = nil
    }
}
