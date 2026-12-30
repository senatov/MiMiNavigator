# Runtime diagnostics

MiMiNavigator writes the current process log to `/private/tmp/MiMiNavigator.log`. The app also keeps a rotating log under its Application Support directory. Logs contain local file paths and remote server names; review them before sharing.

## Responsiveness

`[Responsiveness] main-queue-delayed` means the background probe could not receive a main-queue reply for at least three seconds (1.5 seconds in Debug) at a one-second monitoring tick. Debug starts sampling earlier so the profiler can attach before the UI recovers. A `[Tabs] delayed navigation` warning measures the time from initiating a tab change to starting directory navigation when it takes at least 150 ms. It records the measured delay, process ID, thread count, memory footprint, active operations, and the four most recent completed operations. `main-queue-recovered` records the total delay. `monitor-gap` means the background probe itself stopped running for more than ten seconds, as can happen when the Mac sleeps; its pending delay measurement is reset.

On a delay, the background monitor asks macOS `sample` for one second of stacks from MiMiNavigator only. It attempts at most one sample per five minutes and keeps the three newest successful reports under `~/Library/Application Support/MiMiNavigator/Logs/Stalls/`. The reports stay local and may contain paths. Review them before sharing. If macOS denies sampling, the app logs the failure without requesting elevated access.

The log includes the last four monitored input categories (mouse button, Tab or Escape), without typed text. The activity snapshot reports the total active count and lists at most eight oldest active and four recent completed operations. It currently tracks directory scans, recursive directory sizing, column Autofit, menu tracking, cache trimming and resource monitoring. Empty `active` does not prove that the app was idle: AppKit, SwiftUI, and other work are outside this tracker. To identify the blocking stack, capture a process sample while a delay is happening, for example with Activity Monitor's **Sample Process** command. Match its time and PID to the log.

## Reading an incident

Match the same `incident` across the delay warning, the sample result and recovery. A cooldown means an earlier sample attempt was less than five minutes ago. A monitor gap can reset a pending measurement before recovery.

* For `menu:<id>` in the activity snapshot, find `[MenuTracking]` with the same `id`. The first add or remove notification is logged immediately. The end record summarizes notification counts. Tracking time includes time spent choosing a command. Changes alone do not prove a crash.
* For `trim:<checkpoint>`, match `[CacheTrim]` begin and end in the same process. Only one pass runs at a time. Compare synchronous main-thread work (`syncMs`) with total time including asynchronous waits (`elapsedMs`). The signed footprint change includes concurrent activity across the process. A positive delta alone does not establish a leak.

* Match `mem:sample` and `mem:threads` to resource sampling, `mem:pressure` to memory pressure handling and `mem:periodic` to periodic work. Check the sampled main-thread stack before attributing a delay to an overlapping timer.

## Incomplete folder sizes

Search for `[DirectorySizeService]` and the affected path. A failed shallow listing concerns the immediate children. Recursive enumeration can skip a whole unreadable subtree. Check permission errors and failed metadata reads separately. A failed resource lookup can still yield a size through the stat fallback. Reproduce with the same account and volume before comparing totals.

## Selection, archives and cleanup

* A `[Selection] selectFileByURL missed` warning identifies the requesting function and panel snapshot. A filter may hide a target. Compare visible and total counts and check whether loading was still in progress.
* Ordinary moves also probe archive sessions. A missing session warning is reserved for edits where an archive search result explicitly requires one.
* Hosted Debug tests skip automatic startup services and use an in-memory default cleanup database. Tests with explicit fixture URLs still use files. Match `[Cleanup] database ready` records by process ID and storage type. SQLite waits up to 750 ms for transient locks before reporting contention where its busy handler applies.

## Directory sizes

`[DirectorySizeService] fullRecursive` lines include the scan mode, path, visited entries, elapsed time, and outcome. Standard automatic scans are limited to 200,000 entries or eight seconds. A budget result is cached for the current directory context, and the row leaves size unavailable without marking the directory restricted or launching a larger fallback scan. Cache invalidation after file changes or volume mounts allows a later attempt. Unreadable and cancelled scans have separate outcomes; fallback behavior for paths that cannot be read directly remains available.

## Large flat directories

The list uses the ordinary rendering path below 2,000 entries. At 2,000 entries it sorts and indexes on a worker task, then keeps the visible rows plus three screenfuls on either side in the SwiftUI hierarchy. At 50,000 entries the same bounded path remains in use; the second threshold labels a very large directory for diagnostics and future tuning. File count on one level determines the mode, independent of byte size.

On navigation, column Autofit measures the nearby window first. A utility-priority pass then traverses the rest of the list and measures a bounded sample after scrolling settles. Stale sort and Autofit results are ignored when the list or path changes. A slow initial scan may still occur because the global sort requires all entries before final publication.

## Memory

Debug builds log hidden window types and identifiers under `[WindowLifetime]`. Two seconds after a close, the weak-reference check reports whether the window, its hosted content, and any registered model are still alive. Use repeated searches and heap snapshots to distinguish persistent result buffers from reusable allocator pages.

`[Memory]` logs the process footprint, resident memory, changes between checkpoints, and window counts. Cache release checkpoints use `pressure.trimmed`, `idle.trimmed`, and `window.miniaturized.after-trim`. The periodic idle pass requires 60 seconds without session input and runs at most once every five minutes. Memory pressure and window minimization can still trigger separate passes. These checkpoints report when cleanup finished. The footprint can stay elevated while the allocator retains reusable pages. Compare repeated runs of the same workload to see whether the footprint stabilizes.

## Reading the log

Start with warning and error lines, then inspect surrounding scan, size, and Autofit events. Compare `footprintMB` and `[Memory]` checkpoints across several minutes before treating an increase as a leak. View initialization is not a reliable measure of SwiftUI rendering cost, so constructor logging is intentionally omitted from the breadcrumb toolbar.
