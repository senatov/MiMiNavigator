# Changelog

All notable changes to MiMiNavigator will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and releases now use four numeric components; each component after the major version carries at 9.

## [Unreleased]

## [0.9.3.8] - 2027-01-02

### Added

- Option-click inspection tools and reorganized archive, sharing and folder commands while preserving the quick action bar.
- Per-format archive verification choices for packed and repacked files.

### Changed

- Directory sizes refresh on filesystem event cadence with updated invalidation and persistence behavior.
- Panel menus keep Paste available, reflect tree-panel state and show the opposite destination directly.
- Public MiMiKits synchronized to 4bcb2ece0a31.

### Fixed

- Verify staged archives before replacing originals or recycling sources in Pack, Quick Compress, Temp-Backup and edited archive sessions.
- Drain process output and wait for termination so failed checks, cancellation and pipe pressure cannot publish incomplete archives.
- Isolate binary package verification from git fsmonitor and verify private archive copies without modifying read-only originals.

### Build and diagnostics

- Retire obsolete local maintenance scripts and duplicate vendor data; add regression coverage for archive verification and directory-size refresh policy.

## [0.9.3.7] - 2027-01-02

### Added

- Optional AI error explanations with a dedicated Settings pane.
- Six panel date-format variants, full-year dates and a revised file-conflict dialog.
- Archive damage reports that distinguish the failed ZIP structure instead of reporting a generic extraction error.

### Changed

- Redesigned Find Files criteria and results: clearer basic options, stable columns, middle truncation, full-path details, keyboard opening and a context menu that respects the whole selection.
- Modernized ProgressPanel with byte-based totals, current-directory status and a shared gradient indicator for file operations, navigation, refresh, startup and update states.
- Reworked large copies and SFTP transfers with single-pass directory traversal, pipelining, bounded parallelism, adaptive concurrency and cancellation propagation.
- Opening Volumes now targets the active panel through a native popover.

### Fixed

- Remove missing local directories from panel, selection and Find Files history before opening them, while preserving remote URLs and transient managed mounts.
- Preserve remote scheme and host identity in breadcrumb history and use one remote-scheme policy across navigation and search.
- Keep independent progress operations from replacing the title or status of an active copy, and report physical free space consistently with Disk Utility and `df`.
- Handle read-only and immutable source flags, stalled or phantom directory trees and incomplete folder-size diagnostics without losing the operation state.
- Bounded progress and notice accumulators prevent unbounded memory growth during long-running work.

### Build and diagnostics

- Synchronize public MiMiKits artifacts and revisions automatically, harden release scripts and register the new progress, results and history tests.
- Improved main-queue, memory, scanner and file-operation diagnostics for long transfers and incomplete directory totals.

## [0.9.3.6] - 2026-12-30

### Changed

- MiMiNavigator now asks macOS to close windows on quit to reduce work when reopening the app.

### Diagnostics

- When a folder total looks incomplete, the log now identifies directories that could not be read and failures to retrieve file sizes.
- Main queue delay reports now include memory and thread monitoring activity. Cloud token storage and temporary file cleanup failures also leave a diagnostic record.

## [0.9.3.5] - 2026-12-27

### Changed

- See connected, disconnected and failed sessions in the Connections menu. Each server has one action to connect, retry or disconnect.
- Choose a breadcrumb typeface and style in Settings → Colors → BreadCrumb. The live previews follow your selection, with separate size controls for the path, Parent and hover text.
- Open font and color panels near the control you clicked. The window title now highlights the build number.

### Fixed

- Move Keychain access and folder artwork loading off the main thread. Avoid duplicate navigation after connecting and close incomplete SFTP sessions.
- Release media previews when dismissed and prevent a closing progress window from hiding the next operation.
- Keep remembered selections bounded and show valid choices for disabled or custom Find Files filters.

### Diagnostics

- Record main queue delays, run loop activity and connection timings to help investigate intermittent stalls.

## [0.9.3.4] - 2026-12-22

### Changed

- Distinguish archive and rare file-format artwork. Use registered document icons when available and format-labelled fallbacks otherwise.
- Consolidate icon selection for file panels, thumbnails, search, preview and drag images. Preserve encrypted-archive and disk-image artwork.
- Refresh the README, archive support guide and binary-package build instructions.

### Included from the v0.9.3.3 rebuild

- Optional external-tools setup, configurable text/hex editors, Supergif video conversion and updated archive format support.
- Fix context submenus during refresh and improve cache, sorting, update and runtime diagnostic behavior.

## [0.9.3.3] - 2026-12-20

### Changed

- Launch MiMiNavigator without installing Homebrew or opening Terminal. ZIP and TAR work with macOS tools. Install optional archivers and media tools only when needed.
- Continue without Full Disk Access, or open Settings to review permissions. If macOS stops at the privacy overview, follow the path shown in your system language.

### Fixed

- On shared Macs, tool installation checks Homebrew ownership and lock permissions before starting. If another account manages Homebrew, its owner can run `brew install sevenzip unar`. Then choose Settings → External Tools → Check Tools.
- Returning to MiMiNavigator no longer switches System Settings to a different privacy pane.
- The updater and menu diagnostics use account-specific logs. Temporary cleanup skips files owned by other users. If you cannot update a shared copy, install the app in your own `~/Applications` folder.
- Tool checks now read output while commands run, preventing stalls on large responses.

## [0.9.3.0] - 2026-12-16

### Added

- Collect files from several folders with Add to Shelf, then copy or move them together.
- Edit file attributes for one file or a selection. Apply Finder tags and check which programs have files open from the context menu.
- Choose window materials and adjust the background tint in General settings.

### Changed

- The local context menu puts common actions in a compact top row. Smaller icons keep their full click targets.
- New tabs open at Home in List view by default. Restoring tabs checks disk and folder access first.
- Archive extraction stages files before placing them in the destination to avoid overwriting existing items.

### Fixed

- Programs Using This File opens directly in a single sheet. Refreshing the results keeps the sheet open. Watching the temporary folder no longer triggers repeated refreshes from the app’s own logs.
- The window border follows the toolbar as it appears and resizes. Hovering over a folder in the path now shows the whole raised button and its shadow.
- File panels follow tab changes more reliably. Date sorting respects the minute displayed in the panel.

## [0.9.2.9] - 2026-12-14

### Changed

- Drag a file over a folder in List view to see a raised outline, a larger folder name and icon. The rows stay in place. Reduce Motion turns off the animation.
- Hover and release now use the same panel and folder, including after scrolling or when both panels show the same directory.

### Fixed

- Starting a drag on empty space no longer picks up the previous selection. Cancelling a drag no longer starts a transfer.
- Long drags stay active, and cleanup from an earlier drag cannot clear the next one.
- Drops into the source folder itself or one of its descendants are rejected. Closing the confirmation sheet clears the pending operation.
- Updated the bundled rename filter to preserve joined emoji when cleaning up filenames.

## [0.9.2.8] - 2026-12-12

### December 13 rebuild

- Tree view keeps expanded branches open during refresh. Folder disclosure and row selection work independently, and icons follow the row density.
- Right-click a file to act on it or a marked group. Colored menu icons distinguish transfer directions. Right-click the background to create a file or folder or save clipboard text or an image.
- F2 and Multi-Rename trim spaces around dots and remove invisible noise before checking for duplicate names.
- Network device profiles show when and where a device was seen, saved connections and previously opened folders. Export a profile as JSON or match it against an existing Nmap XML inventory. Closing the discovery window stops new discovery work.
- Repository checks cover the app and the separate MiMiKits checkout. Cleanup removes verified Finder metadata while preserving Git locks.

### Added

- Click **Memory** or **Threads** to open **Advanced Diagnostics**. Live readings include CPU, memory, child processes, directory watchers, SFTP sessions and file cache counts for each panel.
- Choose 16, 20 or 24 pt file icons in Settings and customize the Parent control.

### Changed

- The window title groups the build number with the version and shows the build date. Long filenames keep their endings visible.
- MiMiNavigator checks for updates at launch and every two hours. Decline an update to pause prompts until the next launch.

### Fixed

- SFTP directory links open in the originating panel. When a saved remote connection is unavailable, the panel can return to a previous local folder.
- Panel messages distinguish empty folders, access errors, unavailable servers and filters with no matches.
- Git status checks avoid starting background file monitors. Shutdown now cleans up app-owned helper processes.

## [0.9.2.7] - 2026-12-11

### Fixed

- Find Files renders results correctly after reopening, releases its search model and result buffers on close, and retains explicit column Autofit. The results table uses native selection and row styling.

### Included since the original v0.9.2.6 release

The December 10 rebuild of v0.9.2.6 already included these changes.

- Browse and transfer files over HTTPS WebDAV, browse and copy files with S3-compatible storage, and view LibreNMS status in Network Neighborhood.
- Load saved server credentials in the background, prefer resolved URLs for directory scans, and restore the update-specific shutdown path.
- Preserve marked files when dragging them from a file panel. A plain click still clears the marks.
- Cancel active searches when Find Files closes. Debug logs identify hidden windows and check whether closed windows, hosted content, and registered models are released.
- Close eligible auxiliary windows after 15 minutes without interaction and release Media Info preview resources on close.
- Check SQLite errors in Cleanup, roll back failed directory transactions, and commit the final snapshot and file index together so the scan can resume after a failed write.
- Update the network and remote-storage roadmap and record the outstanding live-server checks.

## [0.9.2.6] - 2026-12-09

### Changed

- Seed a fresh installation with the updated appearance, panel layouts, toolbar, shortcuts, preview rules, and resource graph settings while preserving existing configurations.
- Release rebuildable memory caches under macOS memory pressure, during idle time, and when minimizing the main window. Release cached listings for fully collapsed tree branches and limit the archive inspection cache.

### Fixed

- Move allocator pressure relief off the main thread and coalesce overlapping cache-trim requests.
- Rebuild the Telegram rlottie helper against the selected Xcode toolchain after Xcode changes.

### Security

- Remove automatic installation of the bundled Google Drive OAuth client secret and reject release bundles containing the local OAuth credentials file.

## [0.9.2.5] - 2026-12-05

### Added
- Apply photo EXIF capture dates to filesystem creation dates from the thumbnail gallery.
- Append an English place name and capture date to Finder Comments when a photo contains GPS coordinates.
- Batch-convert selected files with the same extension. Preserve metadata and save beside the source files.

### Changed
- Default Media Info & Convert to the source file’s folder and remember explicitly chosen destinations.
- Return keyboard focus to the next file in the current panel after starting a single conversion.
- Preserve both filesystem dates from EXIF when keeping image metadata in image-to-image conversion.
- Recognize WMA, WMV, and ASF for conversion. Encode Ogg Vorbis with stereo downmix for multichannel sources.

### Fixed
- Keep the progress window frame stable while output arrives.
- Trim whitespace when pasting configuration values.

### December 8 rebuild

- Apply the EXIF capture date to both file dates, report outcomes by filename, and offer Undo for eligible photo metadata changes during the current session.
- Restore validated recent local listings and view modes. Refine Preview sorting, graph customization, and per-icon toolbar colors.
- Report rejected Trash moves from Find Files, add input-routing diagnostics, and share tab styling with file panels.
- Quit on closing the last main window and require a double-click to open a Git client from a status badge.
- Bound on-device Cleanup model requests, retain cached verdicts, and handle cancellation.
- Update the vendored Citadel SSH/SFTP dependency, pin private MiMiKits rebuilds, and improve release preflight and DMG styling.

## [0.9.2.4] - 2026-12-03

### Added
- Show photo capture dates and GPS links after thumbnails appear. Choose Apple Maps, Google Maps, Google Earth (Web), or OpenStreetMap in Settings → Panels → Thumbnail map.
- Add Open in Other Panel to the file context menu. It opens the containing folder and selects the file in the other panel.

### Changed
- Add subtle Liquid Glass frames and shadows to thumbnail images.

### Fixed
- Coordinate background reads of cloud-only images and keep the thumbnail grid steady while previews load or resize.
- Restore F2 inline rename after clicking a thumbnail when a filter field had focus.

## [0.9.2.3] - 2026-12-02

### Added
- Choose classic column headers or a compact sort menu in Settings → Panels. Both options have previews, and classic headers remain the default.

### Changed
- Make the active sort column easier to read and give its arrow a larger click target.
- Use the Parent strip for upward navigation and give thumbnail view its own sort menu.
- Put live resource readings inside their charts and move secondary toolbar actions into a menu when the window narrows.

## [0.9.2.2] - 2026-11-27

### Added
- Browse, extract, and create CBZ archives with the macOS ZIP tools. Browse and extract ARC and ZOO using Homebrew's `unar`.
- Use RARLAB's `unrar` for RAR extraction when installed, with `unar` and 7-Zip as alternatives. Create RAR archives when RARLAB's `rar` is installed.
- Show capacity, free space, filesystem details, and eligible eject actions in Volumes. Add experimental shortcuts for mounted Kindle Documents and Android SFTP setup.

### Changed
- Compact the bottom tab strip and add font and appearance controls. Refine Liquid Glass outlines and sharpen navigation, menu, and dialog icons.
- Keep file-operation progress independent from volume navigation. Use a configurable confirmation threshold for routine file operations and show clearer deletion previews.
- Allow manually fitted file-list columns to return to their previous widths from the column menu.

### Fixed
- Exclude the home Music library and Apple TV libraries from automatic Cleanup scans.
- Keep archive passwords out of archive command logs.

## [0.9.2.1] - 2026-11-25

### Changed
- Export SFTP list drags as downloaded file promises so external file destinations receive the file or folder contents.
- Keep ordinary named folders visible when dotfiles are hidden, including entries marked hidden by Finder.
- Improve panel history controls, menu actions, and redundant scan and column-fit work.
- Respect an existing Homebrew prefix owner during first-run tool installation and write installation logs under `/tmp`.

### Fixed
- Restore SFTP copy and move between connected directories while preserving verified destination publishing.
- Isolate the single-instance lock by user so another account's lock cannot block startup.

## [0.9.2.0] - 2026-11-20

### Added
- Share image, video, and audio files through an optional Cloudflare R2 public bucket, copying the direct URL after a successful upload.
- Enable Google Drive, Dropbox, and Cloudflare R2 independently in Cloud Share+Link settings while preserving saved credentials.

### Changed
- Highlight the selected tab in the focused panel and make cached tab changes feel more immediate.
- Coalesce activation refreshes, defer unnecessary scans during rapid tab changes, and skip unchanged automatic column measurements.
- Refresh factory appearance, toolbar, shortcuts, and onboarding defaults.

## [0.9.1.9] - 2026-11-18

### Changed
- Bind SFTP navigation, refresh, file activation, copy, move, and drag operations to the connection represented by each panel URL.
- Stream SFTP uploads and downloads in bounded chunks; publish verified uploads from a temporary remote file and preserve an existing destination when transfer fails.
- Require unit tests in CI while retaining advisory UI tests.

### Fixed
- Keep the other panel in its own directory during SFTP navigation, restore remote-to-remote copy and move, and open remote PDFs by double-click or Enter.
- Queue a second remote refresh when one is already in progress and avoid temporary download filename collisions.

## [0.9.1.8] - 2026-11-13

### Added
- Bundle TelegramMessenger/rlottie as a signed renderer for animated Telegram TGS stickers and Lottie JSON, with GIF, MP4, and first-frame PNG output through FFmpeg.

### Changed
- Remove the python-lottie setup requirement and obsolete tool listing.
- Refresh About with system-font color accents, rlottie and cwebp credits, and current Swift package information.
- Update Telegram conversion and third-party documentation to match the bundled renderer.

## [0.9.1.7] - 2026-11-10

### Added
- Added a closed allowlist of large, stale Xcode and package-manager caches, deterministic review levels, and visible scan-skip diagnostics.

### Changed
- Check current-user open-file paths before cleanup moves selections to Trash; block the operation if a selected path is active or the check is unavailable.
- Require complete cache measurements and preserve parent folders containing user exclusions.

## [0.9.1.6] - 2026-11-09

### Changed
- Kept file-operation progress windows centered and capped their width; show the selected path and destination without flooding the log with duplicate path lines.
- Create destination directory trees off the main thread and check space needed for files still missing at the destination before copying.

### Fixed
- Report per-file copy progress and destination errors for directory copies, including when a previous attempt left a partial tree.
- Explain full-volume Trash failures and how to recover while keeping deletion recoverable.

## [0.9.1.5] - 2026-10-30

### Added
- Added an automatic Cleanup tab that scans eligible locations while the app is unfocused and the system is lightly loaded.
- Added SQLite scan checkpoints and a cross-volume index for exact duplicate files and folders, old installers, temporary files, stale process files, and old empty folders.
- Added on-device Apple Intelligence review of possible remnants from uninstalled apps when the model is available.

### Changed
- Kept cleanup review and Trash actions manual, with individual and duplicate-group selection.
- Excluded cloud storage, development trees, Time Machine destinations, and protected system locations from cleanup suggestions.

### Fixed
- Rechecked duplicate contents and candidate conditions immediately before moving selected items to Trash.
- Resumed background scans from committed directory checkpoints after app restart.

## [0.9.1.4] - 2026-10-28

### Changed
- Made the main-window titlebar more compact with icon-only native sizing, smaller title typography, and grouped action capsules with subtle dividers. Optional icon-and-text actions retain their labels and hit areas.

## [0.9.1.3] - 2026-10-25

### Changed
- Updated the staged improvement plan after publishing the macOS 27 release.
- Combined synthetic-parent detection with row indexing and metadata collection, removing one full scan when preparing sorted rows for flat directories.
- Reused the scanner's ordering for already sorted large file tables, avoiding a second sort and its array allocation while retaining a fallback for changed sort settings.
- Moved large-directory content hashing off the main actor and ignored stale scan results after concurrent refreshes or panel navigation.
- Removed an unused sorted-file table cache and reused sorted rows directly when no synthetic parent entry needs filtering.
- Skipped parent-entry normalization mutations and directory-size lookup construction when publishing flat folders without parent entries or subfolders.
- Bounded large-folder column-width sampling to the selected rows instead of traversing every file in the background.
- Raised the application, private MiMiKits packages, public binary-package wrappers, and future XCFramework deployment target to macOS 27. Version 0.9.1.2 remains the final macOS 26-compatible release.
- Moved CI to the macOS 27/Xcode 27 runner and added a minimum-system-version check before in-app update replacement.
- Kept view modes and the menu toggle visible longer in narrow windows, and made individual toolbar actions available through native overflow.

### Fixed
- Showed the documented release date in the pre-release toolbar badge without covering it with the notice button; the full build stamp remains in the tooltip.
- Selected the mounted DMG's Finder window for release styling and verified its target before changing the layout.
- Prevented file and folder context menus from reading cloud tokens and triggering a Keychain password prompt while opening unrelated actions such as Media & Convert.
- Prevented a downloaded app that requires a newer macOS release from replacing the installed application; a missing or malformed minimum-version declaration also cancels installation.
- Stopped release packaging when the signed app version or executable deployment target disagrees with the release number and required macOS version.
- Made CI detect Xcode failures behind `xcbeautify`; build failures now fail the job, while advisory test failures are reported accurately.

### Planned opportunities
- Evaluate macOS 27 SwiftUI toolbar priorities and overflow controls for narrow Commander windows without maintaining custom overflow behavior.
- Evaluate native reordering for Favorites and other ordered collections, plus item-bound alerts and confirmation dialogs where they simplify state ownership.
- Audit SwiftUI `@State` initialization and `ContentBuilder` changes under Xcode 27; measure build time and runtime behavior before claiming an improvement.

## [0.9.1.2] - 2026-10-23

### Changed
- Adopted four-component release numbers with digits 0-9 after the major version.
- Improved large-directory row updates, column sizing, and contextual Count/Permissions visibility.
- Made filter-history selection and deletion separate accessible controls.
- Validated the next four-component version before starting a new notarized release.

### Fixed
- Opened TAR and TAR.GZ archives with macOS-compatible tar options and surfaced extraction failures.
- Repacked archives into a verified staged file before replacing the original; included hidden entries.
- Retained extracted archive sessions and showed an error when repacking failed.
- Recognized this release as newer than the older three- and five-component version lines.
- Returned immediately from cancelled directory scans and prevented late results from updating panels.

## [0.9.9.8.3] — 2026-09-22

### Changed
- Unified dialog and auxiliary-window buttons with the bottom Commander command-bar design.
- Removed the redundant Open With toolbar item while retaining the complete context-menu workflow.
- Returned Dock-icon presentation to macOS by removing runtime image replacement and forced tile redraws.

### Fixed
- Prevented ordinary Preview selection clicks from opening move or copy confirmation dialogs.
- Restored readable metadata headings, labels, and action controls across auxiliary windows.
- Opened first-use auxiliary windows at their designed size in the center of the invoking main window.
- Constrained restored auxiliary-window frames to the visible screen after display-layout changes.
- Removed oversized translucent glass layers from Connect to Server and related dialogs.

## [0.9.9.7.8] — 2026-09-02

> **Release notes**
> Reliable Parent-row drops, seamless cached navigation, exact active-panel mirroring, and visible progress during signed Release builds.

### Added
- **Panel mirroring** — copy the active panel path, view mode, thumbnail size, filter, selection, and complete column arrangement into the opposite panel's active tab.
- **Parent-row drops** — use the fixed Parent row as a move or copy destination in ordinary local panels.

### Changed
- **Mirror continuity** — preserve all other tabs, their order, and navigation history while suppressing destination autofit so exact column widths survive mirroring.
- **Release diagnostics** — stream filtered build activity to the terminal and retain the complete transcript in `/tmp/mimi_notarize_build.log`.
- **Build metadata** — marketing version updated to `0.9.9.7.8`; build number updated to `145`.

### Fixed
- **Cached navigation** — load previously visited directory rows before publishing the new path so stale content is never shown under the destination.
- **Drop resolution** — preserve archive-root behavior and reject filesystem root while resolving local Parent-row destinations.
- **Release progress** — remove output buffering that made an active signed build appear frozen until `xcodebuild` completed.

## [0.9.9.7.6] — 2026-08-26

> **Release notes**
> Crisper Commander controls, folder-sheet bottom tabs, and a persistent history for detailed in-app operation messages.

### Added
- **Notice history** — a dedicated yellow rivet beneath the passive Test Build badge reveals a numbered, scrollable list of the 32 most recent notices.
- **Operation context** — copy and move results include available source and destination paths together with an exact timestamp.
- **History persistence** — recent notice snapshots survive application restarts without retaining transient action closures.

### Changed
- **History presentation** — saved notices use the same animated pale-yellow card format as individual messages and follow the configured panel-text and accent colors.
- **Bottom tabs** — taller attached-sheet shapes, 14-point light labels, and refined folder icons align tabs with the bottom Commander controls.
- **Rename action** — the command bar uses the conventional text-cursor rename symbol.
- **Build metadata** — marketing version updated to `0.9.9.7.6`; build number updated to `143`.

### Fixed
- **Toolbar text clarity** — pressed controls no longer apply fractional scaling that blurred light-weight labels.
- **History rivet hit testing** — the separate 13-point control stays within the fixed toolbar bounds and exposes an 18-point click target.
- **Badge interaction** — clicking the Test Build badge itself no longer toggles notice history.

## [0.9.9.7.5] — 2026-08-23

> **Release notes**
> Clearer document search, read-only Git status, consistent macOS window behavior, and stronger internal presentation boundaries.

### Added
- **Document content search** — Find Files searches text in PDF and Microsoft Office documents in addition to ordinary text files.
- **Git state presentation** — unobtrusive modified, untracked, ignored, and conflicted badges accompany a compact directory summary without adding repository mutation commands.
- **Active search filters** — Advanced Search exposes current restrictions as concise chips with conflict guidance and a targeted reset action.
- **Presentation policy tests** — focused coverage protects standalone-window restoration, modal decisions, search normalization, and media-conversion phase transitions.

### Changed
- **Find Files presentation** — search rows, columns, typography, controls, and empty states follow the main file-panel design; file names take priority and long locations truncate within their column.
- **Find Files persistence** — manually edited criteria remain authoritative across sessions, and incompatible folder presets normalize automatically before content searches.
- **Window ownership** — independent windows, sheets, file panels, transient popups, and progress UI follow explicit roles and remain scoped to the application and originating window.
- **Semantic design system** — light typography, dimensional controls, section headers, dialog structure, focus, contrast, motion, and accessibility behavior use shared primitives.
- **Architecture boundaries** — presentation state is separated from search execution, scanning publication, media conversion, remote operations, and drag geometry.
- **Build metadata** — marketing version updated to `0.9.9.7.5`; build number updated to `142`.

### Fixed
- **Standalone window restoration** — Find Files and other independent windows return with the main application without stealing focus from unrelated applications.
- **Application-wide blocking** — legacy modal loops and detached floating panels no longer block unrelated workflows.
- **Content-search presets** — folder-only filters can no longer silently suppress PDF, Office, or ordinary file-content results.
- **Conversion cancellation** — cancellation during fallback decisions cannot resume processing or create a duplicate progress lifecycle.

## [0.9.9.7.4] — 2026-08-23

> **Release notes**
> Persistent workspace previews, a clearer Commander action bar, and unified in-app feedback.

### Added
- **Persistent Preview pane** — a resizable trailing inspector follows the active panel selection, renders native file previews, and shows essential metadata without replacing either file panel.
- **Preview controls** — toolbar, Show menu, View menu, and `⇧⌘P` controls toggle Preview while its visibility and width persist between sessions.
- **Unified notifications** — scoped toast and banner queues provide concise success feedback and actionable errors in the window where an event originated.
- **Connection recovery banner** — failed remote connections show endpoint details, readable guidance, dismissal, and a Retry action.

### Changed
- **Commander action bar** — icon, shortcut, and title are visually separated with restrained dividers and no bright internal tiles.
- **Command typography** — lighter system weights and native SF Symbols improve shortcut and label definition at compact sizes.
- **Button depth** — the bottom controls use a stronger border, brighter top highlight, and short shadow while retaining natural hover and pressed states.
- **Cloud feedback** — iCloud and OneDrive Share+Link guidance now uses the shared in-app notification system.
- **Build metadata** — marketing version updated to `0.9.9.7.4`; build number updated to `141`.

### Removed
- **Legacy connection popup** — `ConnectErrorPopupController` is removed after connection diagnostics migrate to the shared banner infrastructure.

## [0.9.9.7.3] — 2026-08-21

> **Release notes**
> A more compact and informative interface, reliable live connection state, macOS-safe shortcuts, and reusable service packages.

### Added
- **Menu bar diagnostics** — the status item now exposes live connection information, current system errors, and clearer application state with a recognizable MiMiNavigator icon.
- **Column presets** — professional panel column layouts can be selected without rebuilding each arrangement manually.
- **macOS-safe shortcuts** — a dedicated shortcut profile avoids function keys reserved by the system and is documented in Settings and the keyboard guide.
- **Reusable packages** — search, media metadata, external-tool, and network discovery services now live in shared Swift package modules.

### Changed
- **Visual system** — the title area, panels, toolbar customization, Settings, tabs, filters, empty states, and bottom command bar use more consistent spacing, typography, focus treatment, and dimensional controls.
- **Panel continuity** — zebra rows continue through unused panel space so short file lists remain visually anchored.
- **Directory ordering** — directories remain alphabetically ordered independently of the file sort key and direction selected by the user.
- **Diagnostics retention** — previous temporary MiMiNavigator logs are preserved beside the current log for post-failure analysis.
- **Dependencies and notices** — third-party packages, acknowledgements, licenses, About details, and README references are synchronized and updated.
- **Build metadata** — marketing version updated to `0.9.9.7.3`; build number updated to `140`.

### Fixed
- **Panel selection** — clicking empty space in the active panel clears the current file selection.
- **Settings lifecycle** — the Settings window closes on the first attempt without flashing back into view.
- **Connection state** — disconnecting a mounted network volume immediately removes it from Connections without requiring an application restart.
- **Menu bar behavior** — clicking the status icon once again shows or hides the main application window.
- **Window geometry** — corrected title icon alignment, top spacing, toolbar density, and command-bar edge insets.

## [0.9.9.7.2] — 2026-08-15

> **Release notes**
> Restore installation through the built-in software updater.

### Changed
- **Build metadata** — marketing version updated to `0.9.9.7.2`; build number updated to `139`.

### Fixed
- **Update downloads** — relative asset paths returned by the MiMiNavigator release proxy are resolved against the HTTPS update-service origin before being opened or downloaded.
- **Install Update** — URLSession no longer fails with `unsupported URL` when downloading the signed DMG from the update window.

## [0.9.9.7.1] — 2026-08-15

> **Release notes**
> Responsive directory-first sorting, stable column sizing during scans, and corrected panel controls and restoration.

### Changed
- **Directory-first sorting** — folders remain above files for every direction while each group follows the selected Name, Date Modified, Size, Kind, Owner, or item-count column.
- **Persistent size hydration** — validated directory sizes are loaded from SQLite in batches before publication and sorting, reducing transient RAM use and making repeated sorts react immediately.
- **Column autofit scheduling** — pending autofit work is cancelled while a directory loads or recalculates metadata, then resumes after the final rows arrive without making columns oscillate.
- **Sort indicators** — compact raised header controls show the active direction in blue while preserving the full header hit target and column reordering.
- **Build metadata** — marketing version updated to `0.9.9.7.1`; build number updated to `138`.

### Fixed
- **Header interaction regression** — sort clicks and the Autofit On/Off submenu work again by restoring the known-good pinned header topology above the native scroll overlays.
- **First-click size sorting** — cached folder sizes are available before the first comparator pass instead of appearing only after a later refresh.
- **Scrollbar geometry** — jump controls and native tracks no longer overlap, disappear behind the header, or extend into each other.
- **Panel restoration** — automatic mount reconnection no longer replaces the right panel path restored from the previous session.
- **Autocomplete ownership** — path suggestions remain attached to MiMiNavigator and no longer float above unrelated applications.

## [0.9.9.7.0] — 2026-08-09

> **Release notes**
> Correct external drag selection and reliable refreshes after other applications change a directory.

### Changed
- **Activation refresh** — returning to MiMiNavigator now performs a disk-backed panel refresh instead of accepting a recent directory cache as authoritative.
- **Drag diagnostics** — row hit-test logs include window, document, and resolved row coordinates so selection mismatches can be traced directly.
- **Build metadata** — marketing version updated to `0.9.9.7.0`; build number updated to `137`.

### Fixed
- **Scrolled-list drag selection** — list-mode DnD resolves the source row through the actual `NSScrollView` document coordinates, including the current vertical offset.
- **Detached parent-row offset** — drag hit-testing no longer counts the fixed `..` navigation strip as a file-table row.
- **External application removal** — deleting an application through AppCleaner or another process no longer leaves a cache-backed panel state that can disagree with the visible directory.

## [0.9.9.6.9] — 2026-08-01

> **Release notes**
> Lower idle memory, faster directory revisits, and reduced background disk scanning.

### Changed
- **Shared row context menu** — list rows report the hovered file to one table-level context menu instead of retaining a complete SwiftUI menu graph and AppKit responder for every row.
- **Bounded icon memory** — file, symlink, and hidden-item image caches now enforce both entry counts and total byte costs, and list icons use a 32-point backing size instead of 128 points.
- **QuickLook requests** — thumbnail generation passes the display size once and lets the backing scale determine pixel density, avoiding dimensions being doubled twice on Retina displays.
- **Directory cache budget** — recent listings retain at most 10,000 file models across all entries in addition to the existing per-directory and LRU limits.
- **Cache-first revisits** — a fresh directory snapshot is published immediately and can skip a redundant disk scan when an active FSEvents watcher covers the path.
- **Watcher integrity interval** — watched local directories receive a periodic full verification every 30 minutes instead of an unconditional scan every five minutes; paths without a watcher keep the five-minute fallback.
- **SQLite runtime policy** — CacheKit uses a bounded 2 MiB page cache, a 16 MiB mapping limit, and 256-page WAL auto-checkpoints.
- **Release destination** — package resolution and signed Release builds explicitly target macOS so connected Apple devices cannot stall the notarization pipeline during device discovery.
- **Build metadata** — marketing version updated to `0.9.9.6.9`; build number updated to `136`.

### Fixed
- **Repeated scan amplification** — incremental FSEvents changes now refresh the directory snapshot, so returning to a recently visited path does not immediately enumerate the disk again.
- **Dropped filesystem events** — `MustScanSubDirs`, user/kernel dropped events, and root changes force a complete scan instead of leaving a cached listing potentially stale.
- **Context-menu retention** — eliminating per-row menu responders removes the principal source of duplicated SwiftUI menu, symbol, accessibility, and responder objects observed in idle heap profiles.
- **Unbounded composed icons** — symlink and OS-hidden icon caches can now release entries under count or memory pressure.

## [0.9.9.6.8] — 2026-07-29

> **Release notes**
> Archive To-Parent transfers, reliable repacking, and persistent-cache efficiency.

### Added
- **CacheKit module** — GRDB-backed SQLite storage provides namespace isolation, TTL expiry, LRU pruning, cost limits, WAL journaling, and schema migrations for reconstructible application caches.
- **Persistent file hashes** — conflict comparison streams SHA-256 in bounded chunks and reuses digests across sessions only while file size and modification time remain valid.
- **Archive To-Parent transfers** — files and marked selections can be dragged from an opened archive to the fixed parent strip and copied or moved beside the archive through the shared file-operation workflow.
- **Drag contact feedback** — the parent strip, file preview, and multi-file badge switch to coordinated green-and-blue contact styling while a valid archive drop is active.
- **Cache health diagnostics** — CacheKit exposes SQLite quick-check results and reports failed archive dirty-session lookups explicitly.

### Changed
- **Two-level directory-size cache** — active entries remain in a bounded in-memory L1 while older valid values are loaded individually from SQLite instead of decoding the complete JSON snapshot at startup.
- **Cache lifecycle** — directory history context, idle age, entry count, and total cost now constrain both memory and persistent cache growth.
- **Bounded directory sizing** — automatic size calculation uses one streaming pass, drains temporary Foundation objects in batches, stops after 200,000 entries or eight seconds, and excludes home, Library, and cloud-storage roots.
- **Idle resource use** — fallback panel scans run every five minutes, configuration snapshots are written only after state changes, and logs are limited to four 8 MB rotation segments.
- **Large directory presentation** — breadcrumb controls now reserve trailing space for History and Favorites, collapse leading path segments before the current directory, and account for control padding to prevent overlap.
- **Large listing memory** — oversized directory listings are no longer retained in navigation LRU, row rendering avoids an enumerated copy, and navigation cancels outstanding directory-size traversals.
- **SQLite write behavior** — cache hits throttle access-time updates, pruning deletes in batches, and transient lock contention uses a bounded timeout.
- **Directory-size invalidation** — shared copy, move, and delete operations clear affected memory and SQLite entries, related descendants, and ancestor sizes.
- **Archive drop routing** — fixed-strip drops are detected by the AppKit drag session and use the same Copy/Move confirmation, conflict handling, progress, and cancellation as ordinary operations.

### Fixed
- **Legacy cache scaling** — the monolithic `dirsize.cache` snapshot is migrated safely and idempotently into SQLite and removed only after successful import, avoiding repeated full-file rewrites.
- **Memory spike diagnostics** — rapid physical-footprint growth and crossings above 512 MB now produce immediate diagnostic warnings instead of relying only on long monotonic trends.
- **Repeated archive drops** — To-Parent no longer animates without producing a transfer after the first archive operation.
- **Archive move repacking** — moving content out marks the active archive session by its stable archive URL, so exit confirmation and repacking remove the moved entry from the archive.
- **Misleading dirty logs** — missing archive sessions no longer report successful dirty tracking.
- **Stale directory sizes** — filesystem mutations no longer leave recursive size values cached under unchanged parent paths.

## [0.9.9.6.5] — 2026-07-20

> **Release notes**
> Reliable external editing and fast timestamped Temp-Backup archives.

### Added
- **Temp-Backup** — F3 creates a timestamped ZIP beside the selected file, directory, or marked set while preserving existing custom F3 bindings.
- **Backup preflight** — large or very large jobs require confirmation and then expose cancellable progress.
- **External-open diagnostics** — launch method, application state, PID, IPC result, and fallback failures are logged explicitly.

### Changed
- **Multiple-item ZIP creation** — selected items are archived directly without first duplicating them in a temporary staging directory.
- **Toolbar presentation** — Temp-Backup uses the native full-color ZIP document icon.
- **Open With structure** — application discovery, descriptor construction, picker handling, and document launch are split into focused files under the 400-line limit.
- **Build metadata** — marketing version updated to `0.9.9.6.5`; build number updated to `134`.

### Fixed
- **Running VS Code delivery** — repeated Open, Open With, and F4 actions deliver the document through VS Code’s reuse-window IPC instead of silently doing nothing.
- **Launch fallback** — failed editor IPC falls back to Launch Services with detailed logging and visible errors.
- **Large backup disk use** — multi-item archives no longer require a full temporary copy of every source item.

## [0.9.9.6.4] — 2026-07-19

> **Release notes**
> File-conflict clarity, operation progress polish, and dependable menu-bar activation.

### Added
- **Content-aware conflict checks** — equal-size source and destination files are compared asynchronously by their actual bytes before metadata is used to describe the conflict.
- **Menu-bar memory indicator** — the application status item shows current memory usage with native compact units and a subtle activity animation.

### Changed
- **File-conflict dialog** — the conflict workflow uses a readable native utility panel, clear source and destination cards, emphasized apply-to-remaining control, and the same dimensional button language as Network Neighborhood.
- **Conflict status messaging** — identical content, differing content, and metadata relationships use distinct system colors, icons, and clearer typography.
- **Operation progress** — progress presentation, completion behavior, window geometry persistence, and the global Close automatically preference are more consistent across copy, move, and delete operations.
- **Menu-bar interaction** — the status item has no menu and treats a primary click solely as a request to restore and foreground MiMiNavigator.
- **Build metadata** — marketing version updated to `0.9.9.6.4`; build number updated to `133`.

### Fixed
- **Cancelled copy results** — cancelling from a file-conflict prompt no longer opens a follow-up result window claiming that zero files were copied.
- **Auto-close interruption** — interacting with an operation window prevents its pending automatic close so the result remains available for inspection.
- **Minimized-window restoration** — clicking the menu-bar icon reliably unhides, deminiaturizes, activates, and raises the main application window.
- **Unwanted status-item menus** — secondary-clicking the menu-bar icon no longer reaches toolbar customization or other unintended AppKit actions.
- **Conflict comparison accuracy** — files with matching size and modification time are no longer assumed identical without comparing their contents.

## [0.9.9.6.3] — 2026-07-15

> **Release notes**
> Network intelligence, History cleanup, dialog layout, and DMG presentation update.

### Added
- **Fing Local API** — optional Keychain-backed integration enriches Network Neighborhood with recognized device names, types, manufacturers, models, and presence.
- **MAC vendor enrichment** — online manufacturer lookup supplements Bonjour, SSDP, router, and Fing discovery without sending credentials.
- **Roadmap** — Nextcloud/WebDAV remote panels and CloudKit settings synchronization are documented as planned work.

### Changed
- **Apple mobile identity** — unresolved `_apple-mobdev2` services display as iPhone / iPad until hostname, router, or Fing evidence identifies the exact class.
- **DMG presentation** — the installer background matches the Finder window, centers a dimensional motion arrow between the app and Applications, and places instructions at the top.
- **Build metadata** — marketing version updated to `0.9.9.6.3`; build number updated to `132`.

### Fixed
- **History duplicates** — directory history is globally unique by normalized path and retains only the newest valid visit.
- **Dialog clipping** — copy/move confirmations and shared HIG dialogs no longer crop long content because of conflicting fixed-size constraints.
- **Archive panel margins** — Create Archive uses standard edge spacing and a sufficient minimum window size.
- **DMG volume icon** — the custom icon is applied after Finder styling and verified after conversion and stapling.

## [0.9.9.6.2] — 2026-07-15

> **Release notes**
> Documentation preview refresh.

### Changed
- **Documentation preview** — replaced the main interface screenshot with a newer, higher-resolution image.
- **Build metadata** — marketing version updated to `0.9.9.6.2`; build number updated to `131`.

### Fixed
- **Release signing** — GUI resource extended attributes are cleared before building so Finder metadata and quarantine flags cannot invalidate code signing.

## [0.9.9.6.1] — 2026-07-10

> **Release notes**
> Cloud Share+Link reliability, credential security, and development badge polish update.

### Changed
- **Google Drive links** — uploaded images now use standard Drive view URLs accepted by TinyURL, with the original public link retained as a fallback.
- **Dropbox credentials** — refresh tokens use Keychain as the primary store and migrate automatically from the legacy local credentials file.
- **Development badge** — the toolbar build badge uses a sharper multicolor cat, a lighter material surface, refined typography, and stronger convex depth.
- **Build metadata** — marketing version updated to `0.9.9.6.1`; build number updated to `130`.

### Fixed
- **Shortener failures** — Google Drive and Dropbox operations copy the original provider link when TinyURL cannot create a short link instead of reporting a false upload failure.
- **Duplicate cloud uploads** — Google Drive no longer encourages a retry after a successful upload, and Dropbox removes the copy created by a failed operation.
- **Dropbox shared-link races** — an already-created shared link is retrieved when link creation returns `shared_link_already_exists`.
- **Dropbox OAuth recovery** — temporary network failures preserve refresh tokens, while revoked `invalid_grant` credentials trigger clean reauthorization.
- **Cloud HTTP validation** — non-HTTP Google Drive, Dropbox, and OAuth responses are rejected instead of being treated as successful requests.
- **Google Drive mount warnings** — the app no longer attempts to create `Public` inside a read-only Google Drive desktop mount.

## [0.9.9.6.0] — 2026-07-09

> **Release notes**
> Preview navigation stability and release pipeline hardening update.

### Added
- **Release mutability validation** — the notarized release pipeline now verifies that GitHub reports `isImmutable=false` after upload.
- **DMG asset state validation** — release publishing now verifies that the versioned DMG asset exists and is fully `uploaded`.

### Changed
- **Release metadata** — marketing version updated to `0.9.9.6.0`; build number updated to `129`.
- **Release documentation** — release notes and README now describe the Preview navigation fix and editable-release requirement.

### Fixed
- **Preview mounted-volume navigation** — background scanner recovery no longer moves a panel from a temporarily unavailable `/Volumes/...` path to `/Volumes`.
- **Stale scanner publishes** — Preview batches and full scan results are skipped when their scanned path no longer matches the panel's current path.

## [0.9.9.5.9] — 2026-07-08

> **Release notes**
> Multi-Rename, reliable navigation, keyboard access, network discovery, and interface consistency update.

### Added
- **Multi-Rename tool** — rename selected items or complete directories with name and extension masks, counters, search or regular-expression replacement, case conversion, live conflict previews, keyboard navigation, safe two-phase renaming, rollback, and focused panel refresh.
- **Complete keyboard focus navigation** — toolbars, menus, settings, dialogs, and network controls participate in the Tab sequence; custom network rows support Enter and Space activation.
- **Expanded network discovery** — network device detection covers additional services and device sources.

### Changed
- **Unified directory navigation** — Favorites, sidebar, tabs, search, context menus, archives, history, and mounted connections use the same synchronized navigation flow.
- **Copy and move confirmation** — drag-and-drop and bottom toolbar operations share one confirmation dialog with consistent Cancel, Copy, Move, Tab, and Shift-Tab behavior.
- **Dialog button presentation** — themed dialog buttons reuse the shared 3D glass surface and indicate keyboard focus with tint, scale, and curvature while preserving confirm and destructive roles.
- **Build metadata** — marketing version updated to `0.9.9.5.9`; build number updated to `127`.

### Fixed
- **Navigation races** — explicit refreshes no longer compete with hidden path mutations or delayed scanner state, preventing stale listings after navigation and rollback.
- **Popup Tab handling** — window-scoped event handling advances the key-view loop before text fields or SwiftUI can send focus behind a modal dialog.
- **Repeated Keychain prompts** — saved network credentials no longer trigger redundant authorization requests.
- **Active-panel zebra contrast** — theme defaults, focus-aware row invalidation, and header state restore clear active-panel striping.
- **Immediate termination feedback** — application windows hide as shutdown begins, cleanup runs behind termination, and the unsafe blocking scan of user-owned temporary JSON files is removed.

## [0.9.9.5.8] — 2026-07-06

> **Release notes**
> Secure automatic update installation and daily update checks.

### Added
- **Automatic update installation** — the updater downloads the notarized DMG, verifies its published SHA-256 digest, Developer ID team, bundle identifier, version, and Gatekeeper status, then replaces the current application and relaunches it.
- **Safe replacement rollback** — installation keeps the previous application until the new copy succeeds and restores it automatically if replacement fails.
- **Automatic update schedule** — MiMiNavigator checks shortly after launch and every 24 hours while it remains open, showing the update window only when a newer release exists.
- **What's New page** — successful update preparation opens the product release section in the default browser before MiMiNavigator restarts.

### Changed
- **Public update metadata** — update checks now use the public `miminavi.tech` release endpoint instead of anonymous requests to the GitHub API.
- **Update dialog** — available releases show their full release notes, download size, installation state, and an Install Update action.
- **Build metadata** — marketing version updated to `0.9.9.5.8`; build number updated to `126`.

### Fixed
- **False “No releases found” result** — update checks no longer fail when anonymous GitHub API access returns HTTP 404.
- **Manual-only updates** — users no longer need to download, mount, and copy the application themselves for future releases.

## [0.9.9.5.7] — 2026-07-06

> **Release notes**
> Per-tab panel view persistence update.

### Changed
- **Per-tab view configuration** — each panel tab now stores its own List, Preview, or Tree mode and restores that mode immediately when selected.
- **New and duplicated tabs** — newly opened tabs inherit the active tab's mode, while duplicated tabs retain the original tab's mode.
- **Session persistence** — tab view modes are encoded with restored tabs and remain available after restarting MiMiNavigator.
- **Build metadata** — marketing version updated to `0.9.9.5.7`; build number updated to `125`.

### Fixed
- **Shared panel view mode** — changing the view in one tab no longer changes every tab on the same panel side.
- **Navigation mode reset** — navigating to another directory or entering an archive no longer discards the active tab's configured view.

## [0.9.9.5.6] — 2026-06-19

> **Release notes**
> External tools and IntelliJ IDEA compare reliability update.

### Changed
- **IntelliJ IDEA compare launch** — the built-in IntelliJ preset now starts through `open -n <IntelliJ.app> --args diff <left> <right>` so a fresh compare session is created even if an old JetBrains backend process is still alive.
- **External tools documentation** — README now has a dedicated setup chapter with Homebrew commands, a tool matrix, official download links, and links to detailed internal docs.
- **Diff tool documentation** — IntelliJ IDEA setup now documents command syntax, folder compare usage, install methods, detected paths, launch behavior, and free/commercial licensing notes.
- **Build metadata** — marketing version updated to `0.9.9.5.6`; build number updated to `124`.

### Fixed
- **Repeated IntelliJ compare** — closing the IntelliJ diff window no longer blocks a later compare request from MiMiNavigator when a stale JetBrains process remains in the task list.

## [0.9.9.5.5] — 2026-06-14

> **Release notes**
> Drag-and-drop window targeting reliability update.

### Changed
- **Native window hit testing** — internal drop fallback now uses AppKit's frontmost-window hit-test instead of manually inspecting the Core Graphics window list.
- **Release hardening** — removed unused JIT, unsigned executable memory, DYLD environment, library-validation, debug, and personal-data access entitlements from Developer ID builds.
- **Build metadata** — marketing version updated to `0.9.9.5.5`; build number remains `123`.

### Fixed
- **Overlapping-window drag release** — dropping a file into a browser or another app no longer opens MiMiNavigator's internal Move or Copy dialog when that app overlaps a file panel.
- **List and Thumbnail parity** — both drag implementations reject internal transfer fallback unless MiMiNavigator is the actual frontmost window at the release point.
- **Stale drop highlighting** — directory highlighting clears when the pointer moves over an overlapping external window.

## [0.9.9.5.4] — 2026-06-12

> **Release notes**
> Cloud Share+Link alias privacy and collision-resistance update.

### Changed
- **Branded cloud aliases** — Google Drive and Dropbox links use `mimiNavi` followed by 8 random Base62 characters, exactly fitting spoo.me's 16-character alias limit.
- **Alias entropy** — the previous short UUID fragment was replaced with roughly 48 bits of URL-safe random space, preventing predictable sequences while preserving collision retries.
- **Developer documentation** — cloud publishing architecture, provider flows, OAuth storage, alias constraints, retry behavior, and regression coverage are documented for contributors.
- **Build metadata** — marketing version updated to `0.9.9.5.4`; build number remains `123`.

### Added
- **Cloud alias regression test** — generates 1,000 aliases and verifies the prefix, length, URL-safe alphabet, and uniqueness.

### Fixed
- **Cloud short-link creation** — branded aliases now fit the service's maximum accepted length.
- **Shortener error reporting** — service error responses are decoded and only real HTTP 409 alias conflicts trigger collision retries.

## [0.9.9.5.3] — 2026-06-11

> **Release notes**
> Cloud Share+Link update for Google Drive and Dropbox.

### Added
- **Dynamic cloud provider selection** — Share+Link detects mounted Google Drive and Dropbox accounts and offers a provider choice when both are available.
- **Dropbox Share+Link** — OAuth PKCE, Keychain refresh-token storage, Public-folder copying, sync-aware shared-link creation, and view-only publishing.
- **Branded short links** — provider links are shortened through the shared spoo.me integration and copied directly to the clipboard.

### Changed
- **Google Drive publishing** — retains view-only and editable permissions while sharing the common provider-selection and short-link flow.
- **Public folder handling** — missing Google Drive and Dropbox `Public` folders are created automatically when the mounted drive is writable.
- **Release pipeline** — obsolete archive tools were removed and clean release rebuild behavior was restored.
- **Build metadata** — marketing version updated to `0.9.9.5.3`; build number remains `123`.

### Fixed
- **Dropbox synchronization** — shared-link lookup and creation retry while newly copied files are still being indexed.
- **Dropbox OAuth timeout** — authorization no longer waits indefinitely when the callback cannot return.
- **Destination collisions** — existing Dropbox Public filenames are preserved through collision-safe destination naming.
- **Shortener fallback** — long provider URLs are not copied when branded shortening fails; temporary service failures and alias conflicts retry with a new alias.

## [0.9.9.5.2] — 2026-06-11

> **Release notes**
> Navigation, panel layout, file-operation feedback, and Finder-style context menu update.

### Added
- **Native Option menu alternatives** — file and folder operation submenu items are prepared as AppKit alternates and appear live while Option is held without closing the context menu.
- **Multi-selection Get Info** — Get Info can open Finder information windows for all marked items.
- **Tab hover details** — compact AppKit hover popups expose full tab paths without expanding the bottom status strip.

### Changed
- **Build metadata** — marketing version updated to `0.9.9.5.2`; build number updated to `123`.
- **Bottom panel layout** — tabs moved into the status strip and gained wider glass surfaces, stronger active-state colors, and restored persisted paths.
- **Parent-directory strip** — parent navigation is now a full-width glass control with dedicated button styling, cursor tracking, readable active colors, and animated feedback.
- **Table headers** — header height and text placement were adjusted for even top and bottom spacing.
- **Release notes storage** — version-specific files were replaced by one current `RELEASE_NOTES.md` used by the publishing script.
- **Release pipeline** — branch and tag publication now happens only after the DMG has been built, signed, notarized, and stapled.
- **Documentation screenshots** — interface previews were refreshed for the current panel layout.

### Fixed
- **Directory selection fallback** — refresh and navigation preserve an existing valid item, select the first real row when no known target exists, and clear stale selection for empty directories.
- **Archive initial selection** — opening an archive now selects its first real entry when no remembered selection exists.
- **Get Info availability** — directory and multi-selection context menus now expose the same Get Info action already available for files.
- **Stale archive progress panel** — fast atomic file operations cannot update or complete an old archive HUD.
- **Unnecessary move progress popup** — successful single-file atomic moves, including drag-and-drop moves after archive creation, no longer show the yellow progress panel.

## [0.9.9.5.1] — 2026-06-04

> **Release notes**
> Breadcrumb hover lens clarity and release metadata update.

### Changed
- **Build metadata** — marketing version updated to `0.9.9.5.1`; build number updated to `122`.
- **Breadcrumb hover lens** — hovered path segments now use a stronger convex 3D lens treatment with layered highlight, inner shadow, and raised drawing order above adjacent breadcrumb items.

### Fixed
- **Breadcrumb hover text clarity** — hover enlargement now uses a real font-size change instead of scaling the rendered button, keeping the segment title sharper while preserving the enlarged lens effect.

## [0.9.9.5] — 2026-05-31

> **Release notes**
> Drag-and-drop file operation stability, breadcrumb polish, managed mount cleanup, and progress panel hardening release.

### Added
- **Breadcrumb segment components** — path separators and segment rendering are split into focused views with hover expansion for shortened path elements.
- **External file drop view** — external app drops are isolated from normal mouse tracking so panel hover and splitter tracking remain responsive.
- **Progress panel components** — copyable log text, action button, interaction view, window subclass, layout, constraints, frame handling, and delegate logic are split into smaller files.
- **Managed mount cleanup scheduler** — app-managed mount directories are cleaned after startup and disconnect without deleting non-empty user data.

### Changed
- **Build metadata** — marketing version updated to `0.9.9.5`; build number updated to `121`.
- **File context menu structure** — actions, labels, menu items, sections, and visibility rules are extracted from the monolithic menu file.
- **Breadcrumb truncation** — long paths keep useful leading and trailing context, separators remain visible, and hover diagnostics were tightened.
- **Drag-and-drop transfer flow** — internal drag state is ended before file operations start, reducing modal-dialog conflicts during move/copy confirmation and conflict handling.
- **Packages submodule** — updated to include breadcrumb truncation and managed mount cleanup support from MiMiKits.

### Fixed
- **Conflict dialog freeze after internal move** — progress-panel event monitoring no longer reads `NSEvent.keyCode` from mouse events while an AppKit conflict alert is running.
- **Progress panel auto-close** — mouse movement and unrelated main-window events no longer cancel the successful-operation auto-close timer.
- **File conflict dialog routing** — conflict resolution now uses an AppKit modal alert path and safely resumes pending operations on dismissal.
- **Move-to-self replacement safety** — file operations skip same-source/same-target replacement cases and perform destructive target removal off the main actor.
- **Divider hover highlight** — the middle panel splitter again receives hover tracking after external drop overlay updates.
- **Destination write preflight** — copy and move detect unwritable or missing destination folders before entering long file-manager operations.
- **Managed mount history/favorites** — unavailable app-managed SMB mount paths are shown as unavailable instead of navigating into stale mount roots.
- **External drag view hierarchy** — external drop handling no longer adds an unsupported subview directly to `NSHostingController.view`.

## [0.9.9.4] — 2026-05-27

> **Release notes**
> Media conversion presets and external tool self-repair release.

### Added
- **External Tool Doctor** — Settings can now check optional tools and repair missing or broken Homebrew-installed dependencies.
- **Media conversion presets** — Convert Media now exposes VLC-style presets for MP4 H.264/HEVC VideoToolbox, MOV ProRes, MKV H.264, WebM VP9, high-quality GIF, ffmpeg palette GIF, frame extraction, and audio extraction.
- **External media tools** — Settings and About now list FFmpeg, ffprobe, gifski, and VideoToolbox references with install/license links.
- **IntelliJ IDEA compare tool** — Diff Tool settings now detect IntelliJ IDEA Community/Ultimate and use `idea diff` for file and directory comparison when available.

### Changed
- **MP4/MKV defaults** — video presets now prefer Apple VideoToolbox encoders instead of `libx264` defaults, reducing bundled GPL assumptions when using external FFmpeg.
- **Media dependency checks** — Convert Media now validates FFmpeg/gifski availability before conversion and offers install/reinstall repair when dependencies are missing or incomplete.

### Fixed
- **Archive tool repair** — 7-Zip missing-tool prompts now use the shared external tool repair flow.

## [0.9.9.3] — 2026-05-24

> **Release notes**
> View-mode parity, Preview drag-and-drop, Tree view, and autosave release.

### Added
- **Tree view mode** — third toolbar view mode with lazy expandable directory rows and metadata columns.
- **Periodic configuration autosave** — state, preferences, panel paths, tabs, sort state, and startup cache save every 30 seconds in addition to exit.
- **Preview/tree keyboard callbacks** — non-list views now register panel navigation callbacks for arrows, PageUp/PageDown, Home/End, and mark+move flows.

### Changed
- **Unified marked-file state** — Preview mode now uses `AppState.markedFiles` instead of a local thumbnail-only selection set.
- **Shared sorting header** — Preview and Tree modes show the same sortable table header as List mode.
- **Preview drag routing** — SwiftUI thumbnail drags now report source panel state into `DragDropManager` and can complete internal drops even when AppKit/SwiftUI drop destinations do not fire.

### Fixed
- **Ctrl+A in Preview mode** — mark-all now visibly selects the same files and operation targets as List mode.
- **Preview DnD to opposite panel** — internal drag release is resolved by window coordinates and opens the normal transfer confirmation.
- **Wrong source panel on row drops** — drop handlers use the recorded drag source panel instead of guessing from the destination.

### Changed
- **Conflict dialog wording** — renamed `Keep Both` to `Save as Copy` and changed the dialog copy to explain that the destination file is preserved while the incoming file receives a unique name.
- **Directory operation policy** — copy/move now treats selected top-level directories as opaque items through system file operations; app-managed remote mount directory deletes now remove the directory root in one operation.
- **Dependency cleanup** — removed unused `VLC`, `FileProvider`, and `swift-system` package references from the app target and About credits.

## [0.9.9.0] — 2026-05-15

> **Release notes**
> File operations engine overhaul — clipboard paste, directory copy fix, progress panel UX.

### Fixed
- **Directory copy POSIX error 2** — root directory entry was missing from `DirSizeCalculator.flatList`, so `createDirectoryStructure()` never created the target subdirectory; all files inside failed with "No such file or directory"
- **Cancel shows "✅ Done"** — `complete()` was called from `defer` after `cancel()`, overriding the cancelled state; now `complete()` is a no-op when already cancelled
- **Delete progress title showed "Copying..."** — `performDelete` used `type: .copy`; added `FileOpType.delete` case with proper L10n strings
- **Package directory double-entry** — `DirSizeCalculator` added both a directory entry and an opaque-file entry for `.app`/`.bundle` packages, which could conflict during `createDirectoryStructure`

### Changed
- **Clipboard paste via FileOpsEngine** — `ClipboardManager.paste` now delegates to `FileOpsEngine.copy/move` instead of manual per-file `FileOpsService`; gains progress panel, strategy selection, directory structure creation, and TC-style conflict resolution
- **FileOpsEngine split into 9 files** — 616-line monolith split by responsibility: `+Conflict`, `+Move`, `+Delete`, `+Simple`, `+ManySmall`, `+FewLarge`, `+StreamCopy`, `+Helpers`
- **TC-style progress panel** — cancel and success auto-dismiss after 0.4s; OK button only shown on errors
- **Log wipe on launch** — `/tmp/MiMiNavigator.log` and Application Support log are now wiped on each app start
- **Notarize script resilience** — handles immutable GitHub releases by deleting and recreating if `--clobber` fails
- **Removed dead code** — `startOKPulse()` animation (26 lines), unused `coordinator` parameter, legacy `paste(to:)` without engine

## [0.9.8.9] — 2026-05-13

> **Release notes**
> Google Drive sharing and Media Info polish release.
> Reduces repeated Keychain prompts for Google Drive sharing, improves image links for blogs,
> and separates photo capture dates from cloud filesystem dates.

### Added
- **Persistent Google Drive token cache** — OAuth access/refresh tokens are cached in `~/.mimi/google_drive_token_cache.json`; Keychain remains a fallback
- **Blog-friendly Google Drive image links** — image share links use `https://lh3.googleusercontent.com/d/<fileID>=s0`
- **Photo Date in Media Info** — EXIF capture date is shown separately from filesystem file dates
- **Spotlight metadata fallback** — sparse JPEGs show available Spotlight fields when embedded EXIF is missing
- **Google Drive share-link publishing docs** — documented the `Copy Share Link` flow, Google OAuth app credentials, Keychain token storage, and the mounted `My Drive/Public` sidebar behavior

### Changed
- **Media Info file dates** — `Created` / `Modified` labels now read `File Created` / `File Modified`
- **Media Convert button** — primary-style button makes the convert action more visible
- **Version metadata** — marketing version updated to `0.9.8.9`

## [0.9.8.8] — 2026-05-13

> **Release notes**
> Large directory performance, Canvas cell rendering, scroll stability release.
> Directories with 19k+ files load in 13s instead of 231s. Column cells use Core Graphics Canvas
> for hard-clip rendering without truncation ellipsis. Background refresh no longer hijacks scroll.

### Added
- **Generic scan timeout (20s)** — all directories now have a scan deadline, not just `/Volumes/`
- **Adaptive cooldown** — large dirs get `min(duration×3, 120s)` cooldown between rescans
- **Cache fallback on timeout** — stale listing served from `DirectoryContentCache` instead of blank panel
- **Task.isCancelled check** — scan loop checks cancellation every 500 items for responsive timeout
- **AutoFit sampling** — column width measurement samples max 500 files (first 200 + every Nth)
- **Resize↔autofit loop breaker** — `resizePostAutoFitGrace` (2s) prevents infinite autofit cycles
- **Canvas cell rendering** — metadata columns (date, size, owner, childCount, group) rendered via `Canvas` draw call; no `…` truncation, hard clip at column edge, auto-redraws on resize
- **`navigationScrollPending` guard** — `scrollToSelectionFromState()` only fires on explicit navigation, not background refresh
- **`hasCustomView` on ColumnID** — distinguishes Canvas-renderable columns from custom SwiftUI views (kind, permissions)
- **Find Files Advanced Search** — date pickers, size unit picker, pruned macOS bundle containers
- **F2 inline rename** — `RenameKit` Swift Package
- **`ParentNavigationStripPanel`** — extracted as standalone component
- **`ToolBarIconButton`** — lightweight toolbar button style replacing navigation toolbar buttons

### Changed
- **Name column cap** — autofit limited to 45% of container width; user can drag wider
- **Name truncation** — `.middle` → `.tail` — file name beginning always visible
- **childCount default width** — 50pt → 56pt
- **Transfer dialog fonts** — macOS HIG: 13pt bold title, 11pt secondary description, 10pt tertiary paths
- **`fileKindOrderFromModel()`** — sort comparator uses `CustomFile` flags instead of re-fetching `url.resourceValues`
- **`ToolbarCustomizeView`** — rewritten with `ToolbarCustCoord` coordinator

### Fixed
- **UI freeze on 19k-file directories** — scan timeout + adaptive cooldown + autofit sampling
- **Phantom auto-select on scroll** — background refresh scroll hijack eliminated
- **Column resize stale clip** — Canvas re-renders automatically on `frame(width:)` change

## [0.9.8.6] — 2026-05-10

> **Release notes**
> Geo-tag photo badge and GPS Media Info release.
> Adds compact geotag badges for photos with GPS metadata, surfaces map links in Media Info,
> and polishes breadcrumb navigation and copy behavior.

### Added
- **GeoTag badge on geotagged images** — after directory scan, EXIF GPS metadata is read from JPEG/HEIC/TIFF/DNG/RAW files in a background thread; files with GPS coordinates show a compact orange globe badge on the file icon
- **GeoTagScanner in ScannerKit** — new `GeoTagScanner` enum provides `detectGeoTaggedPaths(_:)` and `applyGeoTags(_:to:)` for shared package-driven GPS metadata detection
- **Breadcrumb root segment** — local filesystem breadcrumb paths now start with a visible `/` root segment, making absolute paths clearer and root navigation direct

### Changed
- **Media Info Maps section** — GPS maps links for Apple Maps, Google Maps, and OpenStreetMap now appear near the top of the info card
- **Media Info navigation buttons** — previous/next media buttons are larger and styled consistently with the rest of the macOS UI
- **Breadcrumb navigation controls** — back, forward, and parent-directory buttons now use arrowshape SF Symbols for clearer toolbar affordance
- **Version metadata** — marketing version updated to `0.9.8.6`; build number updated to `117`

### Fixed
- **GeoTag badge refresh** — the badge now survives NSTableView row reuse and scanner republish cycles
- **Breadcrumb Copy path** — right-click Copy path on a breadcrumb segment now copies the actual filesystem path instead of a display path containing unresolved environment variables

## [0.9.8.5] — 2026-05-07

> **Release notes**
> Package split and mounted-volume stability release.
> Moves scanner/archive internals into packages, improves mounted-volume scans, tightens file operation progress,
> and fixes archive, remote connection, dialog, and navigation edge cases.

### Added
- **ScannerKit package ownership** — app-side scanner entry now re-exports `ScannerKit`, keeping scanning logic in the package
- **ArchiveKit package ownership** — archive implementation files were removed from the app target and routed through package APIs
- **Lightweight volume model** — volume metadata support was moved into packages for reuse by scanner logic

### Changed
- **Mounted volume scanning** — `/Volumes` and mounted paths use leaner metadata prefetching to avoid slow or fragile remote-volume lookups
- **File operation progress** — many-small-file copy operations now use hybrid planning and stream-copy progress with live byte updates
- **History and favorites dialogs** — dialog sizing and row behavior were refined
- **Version metadata** — marketing version updated to `0.9.8.5`; build number updated to `115`

### Fixed
- **ArchiveKit public API** — exposed archive process handles and format labels/icons needed by the app UI
- **AES ZIP extraction** — fixed encrypted ZIP extraction behavior
- **Mounted volume exit and scan races** — improved stability around leaving and scanning volume-backed directories
- **Remote connection auth** — fixed connection authentication and SFTP hidden-file filtering
- **Dialog and keyboard focus** — fixed focus handling in dialogs and top-row navigation
- **Open With and Get Info routing** — fixed association handling and kept Get Info out of file operation routing

## [0.9.8.4] — 2026-05-03

> **Release notes**
> SMB mount, connection navigation, and copy conflict polish release.
> Fixes SMB mounting without `/Volumes` write access, makes toolbar connections open in the active panel and sidebar,
> restores panels from history after disconnect, and clarifies copy conflict handling while skipping macOS service metadata files.

### Added
- **Application-owned SMB mount points** — SMB shares can mount under MiMiNavigator's Application Support folder when `/Volumes` cannot be written by the app
- **Remote connections in Finder Sidebar** — active app-managed SMB/remote sessions now appear in the embedded Locations list
- **History-based disconnect fallback** — disconnect restores each affected panel to the nearest previous history entry not belonging to the disconnected server

### Changed
- **Connection dropdown navigation** — toolbar connection actions now open SMB mount paths as local mounted folders and refresh the active panel immediately
- **Copy conflict dialog** — conflict decisions now show clear Existing vs Incoming file cards and explicit `Skip Incoming` / `Replace Existing` actions
- **File operation progress** — the progress HUD is hidden while the conflict dialog waits for a decision and no longer pulses the OK button on completion
- **Version metadata** — marketing version updated to `0.9.8.4`; build number updated to `112`

### Fixed
- **SMB permission failure** — fixed connect failures caused by trying to create `/Volumes/<share>` directly
- **SMB sidebar visibility** — app-managed SMB mounts no longer depend on Finder/system `/Volumes` registration to appear in MiMiNavigator UI
- **macOS service metadata copy** — `.DS_Store`, AppleDouble `._*`, `.localized`, Spotlight, Trash, and other service metadata are excluded from copy plans

## [0.9.8.3] — 2026-04-27

> **Release notes**
> Finder Sidebar and autofit correction release.
> Adds a Finder-like sidebar, makes Console available across R-Menus, improves privacy behavior,
> fixes duplicate and broken sidebar entries, and rewrites autofit layout so both panels size columns independently.

### Added
- **Finder-style sidebar** — toggleable source list with History, Shared/Network, favorites, cloud storage, mounted volumes, AirDrop, Network, and Trash
- **Sidebar context actions** — Open, Console, Open in Finder, Copy as Pathname, and Unmount where applicable
- **Mounted volume unmount** — ejectable local mounts can now be unmounted from the Finder Sidebar R-Menu
- **Privacy purpose strings** — added protected folder, removable/network volume, app data, Music, and Photos usage descriptions

### Changed
- **Console R-Menu coverage** — Console is available from file, directory, multi-selection, background, and Finder Sidebar menus
- **Finder Sidebar source loading** — sidebar no longer refreshes Finder system favorites on every open, reducing protected container prompts
- **Finder Sidebar structure** — split into smaller source, item, row, action, and view files with focused logging
- **Autofit architecture** — split measurement and layout into dedicated files; fixed-column sizing and Name-column sizing are now independent and easier to reason about
- **Version metadata** — marketing version updated to `0.9.8.3`; build number updated to `111`

### Fixed
- **Autofit right panel clipping** — right panel no longer skips resize autofit because resize throttling is now tracked per panel
- **Autofit Size column clipping** — size/date/count measurements now use the same monospaced-digit font used by rows
- **Autofit Name priority** — Name is measured from current rows and fixed columns overflow right only when the measured Name width needs the space
- **iCloud Drive duplicate** — sidebar keeps one working iCloud Drive entry
- **History sidebar item** — replaced broken `x-apple-finder://recents` behavior with MiMiNavigator's own History window

## [0.9.8.1] — 2026-04-24

> **Release notes**
> Find Files and startup polish release.
> Advanced search now has a practical "potential user ballast" workflow with user-chosen age/date criteria,
> better pruning of macOS/runtime-owned locations, and clearer Media Convert-style dialog controls.

### Added
- **Find Files advanced template: Potential user ballast** — searches broad user-writable locations, including `/Library`, while skipping protected OS roots and package/runtime areas that are still owned by installed software
- **Age/date search controls** — user can search by an explicit "since" date or by age in days, months, or years
- **Modified/accessed criteria modes** — choose "not modified", "not accessed", or both, instead of filling separate mandatory fields
- **Deletable-only filtering** — ballast search can skip matches the current user cannot remove

### Changed
- **Find Files dialog redesign** — advanced section and bottom buttons now follow the calmer Settings / Media Convert visual style
- **Search pruning** — Python framework tests, `__pycache__`, package internals, caches, VCS folders, and macOS-controlled locations are filtered out more aggressively when they are part of installed software
- **Search labels** — ambiguous wording such as "Return files only" was replaced with clearer file/folder scope wording

### Fixed
- **Find Files size column** — fixed invalid system-size placeholders in search results
- **Startup remote restore** — saved SFTP/SMB connections no longer trigger noisy credential or invalid-path prompts during app startup
- **Keychain prompts** — reduced repeated macOS Keychain permission prompts for saved remote connections on the same user account

---

## [0.9.7.4.1] — 2026-04-15

> **Release notes**
> Hotfix: unified dialog buttons (glass style), Finder-compatible clipboard.
> Copy/Paste from MiMi to Finder and other apps now works correctly for all file types including `.app` bundles.

### Fixed
- **Clipboard copy/paste to Finder** — pasteboard was writing only `.string` type; Finder and other apps couldn't paste files copied in MiMi. Now writes `public.file-url` via `writeObjects` + text fallback
- **`.app` bundle paste** — application bundles now correctly paste to Finder, other file managers, and between MiMi panels

### Changed
- **Dialog buttons → `DownToolbarButtonView`** — unified glass-style buttons in TransferConfirmDialog, FullDiskAccessOnboarding, AboutView, ToolbarCustomizeView (10 buttons replaced)

---

## [0.9.8] — 2026-04-24

> **Release notes**
> Toolbar Customize polish release.
> The dialog now uses a clearer card-based layout, drag-to-remove works as advertised,
> first right-click reliably brings the panel to the front, and `Done` closes it in one click.

### Changed
- **Toolbar Customize dialog redesign** — clearer section hierarchy, calmer spacing, stronger visual separation between current toolbar and available items
- **Toolbar item chips / palette cells** — updated icon cards, visibility badges, and insertion markers for easier scanning during drag-and-drop
- **Toolbar release packaging docs** — README and changelog now reflect the new release and notarized DMG flow

### Fixed
- **First toolbar right-click opening** — customize panel open is deferred to the next main turn and re-asserts z-order after menu tracking ends, so it appears above other windows immediately
- **`Done` button close race** — closing state is now set before the panel loses focus, preventing the dialog from reappearing and requiring a second click
- **Drag-to-remove behavior** — dropping an active toolbar item back into Available Items now really hides it instead of only resetting drag state
- **Toolbar visibility accounting** — fixed item `menuBarToggle` no longer pollutes customizable visibility counts or minimum-visible-button enforcement

---

## [0.9.7.4] — 2026-04-15

> **Release notes**
> First notarized release with a fancy DMG installer (drag-to-Applications).
> Major feature: Convert Media panel, External Tools registry, context menu overhaul,
> autofit rework, archive timestamp fixes, VLC preview migration.
> 30 commits since v0.9.7.3.

### Added
- **Convert Media feature** — dialog + service with ffmpeg/ImageIO/Lottie support for 20+ formats, wired to context menu
- **Convert Media panel** — non-modal NSPanel (like Network Neighborhood), glass sections, coordinator-based structure
- **VLC video preview** — started migrating Media Info preview from AVPlayer to VLC (`VLCVideoView` / `VLCMediaPlayer`), fallback to file icon
- **External Tools registry** — `ExternalToolRegistry`, `(i)` install popover, Settings pane, `SystemSettingsHelper` deeplinks; killed hardcoded 7z paths
- **System permissions checker** — automatic Full Disk Access / Automation permission detection and onboarding
- **"File Ops" submenu** — cut/copy/paste/duplicate grouped into submenu; added to multi-selection, directory, and background panel menus
- **Background panel menu** — paste, new folder, new file, copy path, add to favorites
- **Fancy DMG installer** — notarized DMG with background image, arrow, and `/Applications` symlink (drag-to-install UX)

### Changed
- **Context menu overhaul** — refactored coordinator extensions, clean menu integration, `⌥ R-Menu` shows File Operations vs. File Type operations
- **Autofit rework** — `AutoFitScheduler` singleton eliminates per-view race conditions; sequential L→R with gap; surplus width → Name column
- **PackDialog** — non-modal NSPanel, autofit surplus→Name, trimmed weighted avg `Σ(w_i²) / Σ(w_i)`
- **DMG/PKG/ISO/JAR** — double-click opens with system, not as archive; extract via R-Menu only
- **`.app` bundle copy** — treat packages as opaque files, no recursion into bundle contents
- **WindowFrameRestorer** — poll-based approach instead of notification-based
- **HIGAutoFocus** — retry 3× with fallback to rightmost button
- **Glass style** — bottom toolbar buttons with glass hover styling
- **Media Info panel** — refactored into smaller logical sections/extensions
- **License updates** — added omaralbeik/VLC and other third-party licenses

### Fixed
- **APFS firmlink double-click** — `URL.resourceValues` lies on `/tmp`, `/var`, `/etc`; now uses `FileManager.fileExists(atPath:isDirectory:)`
- **Archive timestamps** — better ZIP and TAR timestamp preservation during extraction
- **Drag-and-drop** — refactored `DragNSView` helpers, ignore same-panel return drops
- **Reconnect-on-start** — disabled auto-reconnect after manual remote disconnect
- **Startup state restore** — improved restore flow, cleanup noisy logs, block refresh during termination
- **Compilation errors** — fixed function access levels, exhaustive switch for `.convertMedia`

---

## [0.9.7] — 2026-03-17

> **Release notes**  
> This build is all about internals — no shiny new UI, just deep engine work: actor isolation fixes, popup infra refactor, non-blocking path resolution, SFTP error diagnostics, proper `ErrorAlertService`.  
> Running the app daily for a week now, straight from Xcode — catching & fixing live bugs.  
> Expect ~1 more month of active bugfixing, then a public release.

### Fixed
- **`DualDirectoryScanner` brace corruption** — duplicate `func setRightDirectory` declaration + stray closing brace pushed all `private`/`static` methods out of actor scope; 35 compiler errors eliminated
- **`DirectorySizeService` actor boundary** — repeated edit-induced brace drift kept closing actor too early, sending `static func computeShallowSize` / `computeFullRecursive` outside type
- **`NSWorkspace.didMountVolumeNotification` @MainActor** — replaced with raw `Notification.Name("NSWorkspaceDidMountNotification")` and correct `NSWorkspace.shared.notificationCenter` subscription
- **`PathAutoCompleteField` `guard let` on non-Optional NSPanel** — removed spurious guard

### Changed
- **`PopupEventMonitors`** extracted to `GUI/Sources/Features/Popups/` — `@MainActor` class owns NSEvent local monitors; `nonisolated(unsafe)` confined to three `Any?` fields used only in `deinit`; `install()` accepts `onClickOutside` + `shouldDismissOnClick` guard closure + `installResignObserver` flag
- **`FileInfoPopupController`** and **`ConnectErrorPopupController`** moved to `Features/Popups/`; replaced 3×`nonisolated(unsafe)` + `installMonitors`/`removeMonitors`/`deinit` with single `monitors.install(panel:onHide:)`
- **`PathAutoCompleteField.AutoCompletePopupController`** — dropped `@unchecked Sendable`, same monitor migration; `installMonitors(for:)` uses `shouldDismissOnClick` for anchor-rect guard and disables resign observer
- **`ErrorAlertService`** added (`GUI/Sources/Services/`) — `@MainActor enum` with `show` / `confirm` / `promptPassword`; replaces 4× scattered `NSAlert().runModal()` in `DuoFilePanelActions`, `AppState+Navigation`, `AppState+Archive`, `AppState+SearchResults`
- **`updatePath(_:for:)` non-blocking** — `FileManager.fileExists` moved off MainActor into `Task.detached`; `applyPathUpdate` handles pure-UI mutation; eliminates potential NAS/SMB freeze on main thread
- **`RemoteConnectionManager.updateServerResult`** unified — accepts `errorDetail: String?`; success and fail paths both route through it; saves `lastErrorDetail` to `RemoteServer`
- **`ConnectToServerView`** — `connectionError` and `ConnectErrorPopupController` now reset/hidden when user switches server in sidebar
- **`NoOpRemoteFileProvider`** replaces `FTPFileProvider()` stub for SMB/AFP protocols; throws `notImplemented` loudly instead of silently misbehaving
- **`DirectorySizeService.permanentlyUnavailable`** — `registerVolumeMountObserver()` clears `/Volumes/` entries via `NSWorkspace.shared.notificationCenter` on disk mount

### Added
- **`ConnectErrorPopupController`** — yellow HUD popup (same style as `FileInfoPopupController`) shows full SFTP/FTP connection diagnostics; triggered by `⚠` button replacing static red error text
- **`RemoteServer.lastErrorDetail`** — new field stores full `error.localizedDescription` from failed connect attempt

---

## [0.9.6] — 2026-03-10
### Added
- **Breadcrumb hover-expand (Finder-style)** — truncated segments spring-expand on hover
- **Custom thumbnail slider** — macOS Sound-panel style, theme-tinted, 3D knob
- **Scroll jump buttons (3D)** — square embossed buttons at scrollbar edges

### Changed
- **Slider performance** — local State during drag, commit on mouse-up only
- **safeAreaInset** — 40pt to 4pt, scrollbar reaches bottom
- **Slider clarity** — track opacity 0.55, knob 16pt, inner shadow

---

## [Unreleased] — 2026-03-06

### Added
- **Thumbnail View** — new grid-based view mode per panel
  - Toggle list ↔ thumbnail via segmented control (moved to main toolbar, right side)
  - `QLThumbnailGenerator` for images, video frames, PDF pages; SF Symbol fallback for all other types
  - Cell size range **16–900 pt** adjustable via inline slider in status bar
  - Slider appears/disappears with animation only when panel is in thumbnail mode
  - Thumbnail size persisted per panel (left/right) via `UserDefaults`
  - Context menu (R-Menu) fully supported: `FileContextMenu` / `DirectoryContextMenu` per cell
  - Drag-and-drop from thumbnail cells: respects marked files (same logic as list mode)
  - Drag preview: thumbnail image or SF Symbol + item count badge for multi-file drags
  - File name: single-line, `truncationMode(.middle)` — macOS-standard no wrapping
- **View-mode toolbar buttons** — list/grid `Picker` added to `AppToolbarContent` as separate `ToolbarItem(.primaryAction)` in own framed `ToolbarButtonGroup`; switches focused panel's view mode
- **Thumbnail size slider in status bar** — replaces bottom-toolbar slider; sits left of item count, width 90 pt

### Changed
- **`OpenWithSubmenu`** — apps pre-loaded via `_apps = State(initialValue:)` in `init` (was computed inside `body` → caused menu flicker on every hover)
- **`OpenWithService` LRU** — recently-used apps stored per file extension (`openWithLRU` dict in `UserDefaults`), max 5 entries, newest-first; `recordLRU(bundleID:ext:appURL:)` persists app URL for "Other..." picks (`openWithAppURLs` key); `getApplications` restores LRU apps missing from Launch Services list (e.g. GIMP picked via "Other..."); `showOpenWithPicker` calls `recordLRU` after user selection
- **`ToolbarButtonGroup`** — padding `10/4`, spacing `6`, `strokeBorder` `0.5pt`; all `ToolbarItem`s on `.primaryAction` (right side of toolbar)
- **`ViewModeToolbarItem`** — receives `appState` as explicit parameter (not `@Environment`) to avoid macOS toolbar crash: `No Observable object of type AppState found`
- **Thumbnail cell size clamp** — `setThumbSize` now clamps to `16…900` (was `80…300`)

### Fixed
- **`OpenWithSubmenu` flicker** — `.task` did not fire inside `.contextMenu` on macOS; replaced with `State(initialValue:)` pre-load in `init`
- **`AppToolbarContent` crash** — `@Environment(AppState.self)` inside `ToolbarContent` is unreliable on macOS (toolbar renders outside SwiftUI view tree); fixed by passing `appState` as explicit init parameter
- **Unused variable warnings** — `let ms = ...` in `FileTableView+State` replaced with `_ = ...`
- **Spurious `try?` warnings** — removed from `TabManager` and `StatePersistence` (`resolvingSymlinksInPath()` is non-throwing)



### Added
- **Live color theming** — all file row colors (file name, directory name, symlink, selection active/inactive) now read from `ColorThemeStore` and update instantly when changed in Settings → Colors, no restart required
- **Symlink icon visual identity** — symlink folders now rendered with deep blue tint overlay + large yellow arrow badge in bottom-left corner, clearly distinguishable from regular directories at a glance
- **Color presets in Settings** — Default, Warm, Midnight, Solarized themes selectable from dropdown; live preview swatches shown inline
- **Per-token color overrides** — each color token (panel background, file name, dir name, symlink, selection, accent, dialog background) independently overridable via color well in Settings → Colors

### Changed
- **Selection highlight style** — replaced full-width flat rectangle with rounded pill (`cornerRadius 6`, horizontal padding 4pt, vertical 1pt); color sourced live from `ColorThemeStore.selectionActive / selectionInactive`
- **Panel divider** — passive state: 2pt solid grey `alpha 0.55` with white highlight (left edge) and dark shadow (right edge) for 3D raised effect; active/drag state: 5pt orange
- **Panel borders** — 1.5pt soft grey with subtle drop shadow; focused panel slightly brighter than unfocused
- **File selection behavior** — ESC clears marks only, never clears file selection; switching panels auto-selects first file if panel had no prior selection
- **`#colorLiteral` enforced** — all hardcoded color literals in `AliasIconComposer`, `FileRow`, `FileRowView`, `FilePanelStyle` converted to `#colorLiteral` form per project coding standards
- **`FilePanelStyle`** — `orangeSelRowFill` / `yellowSelRowFill` are now compile-time fallbacks only; live values come from `ColorThemeStore` via `FileRow`

### Fixed
- **Alias/symlink badge** — removed orange SwiftUI overlay (was rendering over icon regardless of compositing); badge now composited directly by `AliasIconComposer` using `NSWorkspace` + manual tint/arrow pass
- **`FilePanelStyle` `@MainActor` error** — removed computed vars that referenced `ColorThemeStore.shared` from nonisolated enum context; restored `static let` constants
- **`ColorThemeStore` live update** — `FileRow` and `FileRowView` now hold `@State private var colorStore = ColorThemeStore.shared`; SwiftUI re-renders rows on theme change via `@Observable`

---

## [Unreleased] — 2026-02-24

### Added
- **Citadel SFTP library** — added SPM dependency (orlandos-nl/Citadel 0.7.x) for native SFTP connectivity via NIOSSH. `SFTPFileProvider` uses `SSHClientSettings`, `SSHClient.connect(to:)`, `SFTPClient.listDirectory()` with proper `SFTPPathComponent` parsing (filename, permissions, size, modification date).
- **Disconnect button** — replaced Browse with Disconnect in Connect to Server dialog. Disconnects active session and restores file panel to previous local path.
- **Session context menu** — right-click on session history row: Connect / Disconnect / Delete. Delete terminates connection, removes from keychain and store.
- **Connection reuse** — Connect button reuses existing connection if server already connected (no duplicate sessions). Sets it as active and shows remote directory.
- **Local path restoration** — `AppState.savedLocalLeftPath`/`savedLocalRightPath` remember panel path before switching to remote; restored automatically on disconnect.

### Fixed
- **Network Neighborhood menu** — was setting unused `appState.showNetworkNeighborhood` flag; now calls `NetworkNeighborhoodCoordinator.shared.toggle()` same as toolbar button.
- **Show/Hide Hidden Files menu** — was missing `forceRefreshBothPanels()` after toggle; panels now refresh immediately.
- **Refresh Panels menu** — now refreshes both panels (was only focused panel); renamed to "Refresh Panels".
- **SMB mount Unicode failures** — `mount_smbfs` failed on share names with curly quotes (‘kira’s’), combining diacriticals (öffentlicher), spaces. New `sanitizeMountName()` normalizes Unicode (NFC), strips unsafe characters, keeps only alphanumerics/hyphens/dots.
- **Dialog centering** — Connect to Server, Network Neighborhood, Find Files dialogs now open centered over main window.

### Removed
- **Brief View menu item** — removed unimplemented stub (Norton Commander legacy, not applicable).

### Changed
- **Multi-vendor router web UI support** — MiMiNavigator can now open admin panels for TP-Link, Netgear, D-Link, Asus, Linksys, Mikrotik, and Huawei routers, not just Fritz!Box. `NetworkHost.routerDomain` maps router names to vendor-specific domains (`tplinkwifi.net`, `routerlogin.net`, `router.asus.com`, etc.). Extended `routerKeywords` with model-specific names (Archer, Nighthawk, RT-AX). HTTP exceptions in `Info.plist` now fully utilized by network discovery code.
- **MAC vendor lookup improvements** — `MACVendorService` now uses actor-based caching for instant repeated lookups, respects API rate limits (1 req/sec), and shows error messages ("Network error", "Rate limit exceeded") instead of silently failing. Timeout reduced from 5s to 3s for better responsiveness.

### Changed
- **Packages/ extracted to private git submodule** — `NetworkKit`, `FavoritesKit`, `LogKit` moved to private repo `github.com/senatov/MiMiKits`, connected back as git submodule at `Packages/`. Xcode project unchanged, full debug/edit/commit workflow preserved.
- **Package.resolved now tracked** — Following Apple's recommendation for app projects, `Package.resolved` is now committed to ensure reproducible builds across all developers. Added exception in `.gitignore` for `xcshareddata/swiftpm/Package.resolved`.
- **Submodule packages: added .gitignore** — Created `.gitignore` files for `LogKit` and `NetworkKit` packages to prevent tracking user-specific Xcode files (`xcuserdata/`, scheme management).

### Added
- **Top menu — real actions wired** (was all stubs before)
  - **Files**: Pack marked files via `ContextMenuCoordinator`, Quit via `NSApplication`
  - **Mark**: Select All, Unselect All, Invert, Select by Pattern, Unselect by Pattern, Select Same Extension — all via `AppState`/`MultiSelectionManager`
  - **Commands**: Find Files (`FindFilesCoordinator`), Open in Terminal, Open in Finder, Toggle Panel Focus
  - **Show**: Refresh Panel, Show/Hide Hidden Files (`UserPreferences`)
  - **Configuration**: Keyboard Shortcuts (`HotKeySettingsCoordinator`)
  - **Start**: New Tab, Duplicate Tab, Close Tab, Next Tab, Previous Tab — via `TabManager`
  - **Help**: Keyboard Shortcuts, Visit GitHub; stubs for unimplemented items show `NSAlert`
  - `AppStateProvider` — `@MainActor` weak singleton bridge so menu closures reach live `AppState`

- **Inline panel filter bar** — real-time file filtering in status bar
  - SwiftUI `TextField` with system `controlBackgroundColor` background (HIG-compliant)
  - Blue focus ring `1.5pt` on active, thin `0.5pt` at rest
  - `×` clear button appears/disappears with animation
  - `chevron.down` opens history popover — per-item `×` delete button, no duplicates
  - Persistent history per panel (max 16 entries) via `UserDefaults`
  - Real-time filter: every keystroke filters `CustomFile.nameStr` (case-insensitive)
  - `PanelFilterHistory` — `@MainActor ObservableObject`, `add()` deduplicates automatically
  - Integrated into `SelectionStatusBar` between disk space and item count labels

### Changed
- **CI workflow** — migrated from broken `macos-latest` + `Xcode_16.1` to `macos-26` + `Xcode 26.2`
  - Switched to `xcbeautify --renderer github-actions` for annotated build output
  - Added 15-minute timeout on `xcodebuild test` (known Xcode 26 hang issue)
  - Added GitHub Actions Job Summary step

- **UI dividers** — panel and column separator colors:
  - Passive: pale orange `rgba(255,179,102, 0.45)`, `0.5–1pt`
  - Hover: pale blue `rgba(115,184,255, 0.85)`, `1–2pt`
  - Drag: red-orange `rgba(242,97,26, 0.90)`, `1–3pt`

### Removed
- Panel focus border (orange glow) — removed from `FileTableView+Subviews` and `FilePanelView`

---

## [0.9.3] - 2026-02-14

### Added
- **Compact progress dialog** for file operations (copy/move/delete/pack)
  - Shows operation title, current file name, N/M counter, native progress bar, Stop button
  - Auto-closes on completion — no OK button needed
  - Cancellation support via Stop button
- **Progress bar in Find Files dialog**
  - Linear progress bar at bottom during search
  - Shows currently scanned directory path (truncated from head)
  - Stats: dirs/files/archives/elapsed time
- **ComboBox with history** for Find Files fields
  - Search for, Search in, Find text — all NSComboBox with dropdown history
  - Up to 32 values per field, no duplicates, newest first
  - Persisted in UserDefaults between sessions
  - Auto-complete, Enter-to-search support
- **Word-Einstellungen visual style** for Find Files dialog
  - Bold section headers with colored SF Symbol icons
  - Colored icons per field (orange doc, blue folder, purple text search)
  - Options with colored toggle icons (indigo, teal, blue, brown)
  - Subtle blue borders on input fields and section containers

### Fixed
- **Drag-drop multi-file selection loss** — internal drags now read from DragDropManager directly
- **Garbled non-ASCII filenames** in Move/Copy dialog (Cyrillic, emoji)
- **Exclusive panel marking** — marking files on one panel clears marks on the other

### Changed
- File operations (copy/move/delete/pack) show progress dialog during operation
- Silent auto-close after completion (no completion confirmation dialog)

## [0.9.2] - 2026-02-14

### Added
- **Tab Support (Stage 1 — Data Model)**
  - `TabItem` model: path, display name (macOS FileManager.displayName), archive state
  - macOS-standard middle truncation for tab names
  - `TabManager` per panel: add, close, select, next/prev (wraps around)
  - Minimum one tab guaranteed per panel (last tab cannot be closed)
  - Max 32 tabs per panel limit
  - New tab inserted after active tab
  - Tab persistence via UserDefaults (save/restore between launches)
  - Path validation on restore — stale tabs auto-removed
  - Factory methods: `TabItem.directory()`, `TabItem.archive()`
  - `AppState` integration: `leftTabManager`, `rightTabManager`, `tabManager(for:)`
  - `PreferenceKeys` extended: `leftTabs`, `rightTabs`, `leftActiveTabID`, `rightActiveTabID`
  - `StatePersistence` extended: save/restore tabs on exit/launch

- **Tab Bar UI (Stage 2)**
  - `TabBarView` — horizontal scrollable tab bar above breadcrumb in each panel
  - `TabItemView` — individual tab with macOS-style truncated name, folder/archive icon, close button
  - Tab bar auto-hides when single tab (clean single-tab experience)
  - Active tab: highlighted background, accent border, orange folder icon, medium font
  - Hover: close button appears, subtle background, separator border
  - Close button hidden on only-remaining tab (cannot close last tab)
  - Auto-scroll to active tab on switch
  - Tooltip shows full path on hover
  - Tab click syncs panel path, scanner, and file list
  - Tab close navigates to adjacent tab automatically
  - Directory navigation (`updatePath`) syncs active tab path
  - Archive entry (`enterArchive`) syncs tab with archive state
  - Integrated into `FilePanelView` above breadcrumb

- **Open in New Tab Action (Stage 3)**
  - `FileAction.openInNewTab` added to file context menu enum
  - `DirectoryAction.openInNewTab` — replaced TODO with full implementation
  - Directory: opens directory in new tab on same panel
  - Archive file: extracts and opens as virtual directory in new tab
  - Regular file: opens containing directory in new tab
  - Symlink directories resolved before opening
  - Shortcut hint `⌘T` shown in both file and directory context menus
  - `FileContextMenu` updated with "Open in New Tab" item
  - `DirectoryActionsHandler.openDirectoryInNewTab()` — validates path, adds tab, navigates
  - `DirectoryActionsHandler.openFileInNewTab()` — archive-aware, handles regular files
  - `FileActionsHandler` dispatches `openInNewTab` to shared implementation

- **Fix: Archive Open behavior — Total Commander style (Stage 3.5)**
  - Context menu "Open" on archive files now opens archive as virtual directory
    (was incorrectly delegating to Finder/Archive Utility via NSWorkspace)
  - `FileActionsHandler.openFileOrArchive()` — archive-aware Open action
  - Context menu "Open" on directories now navigates into directory
    (was a no-op stub "handled by double-click")
  - `DirectoryActionsHandler.openDirectoryInPlace()` — enters directory in current tab
  - Double-click behavior unchanged (already correct in FilePanelView)

- **HotKeys for Tabs (Stage 4)**
  - `HotKeyAction`: `newTab`, `closeTab`, `nextTab`, `prevTab`
  - Default bindings: `⌘T` (new tab), `⌘W` (close tab), `⌘⇧]` (next), `⌘⇧[` (prev)
  - `⌘T` on directory → new tab with that directory
  - `⌘T` on archive → new tab with extracted archive
  - `⌘T` on file → new tab with containing directory
  - `⌘T` with nothing selected → new tab with current path
  - `⌘W` closes active tab (ignored if only one tab)
  - `⌘⇧]` / `⌘⇧[` cycle through tabs with wrap-around
  - All tab switching syncs panel path, scanner, and file list
  - User-configurable via HotKey Settings (same system as all other shortcuts)

- **Tab Context Menu (Stage 5)**
  - Right-click on tab shows context menu (Safari/Finder style)
  - Close Tab (⌘W hint), Close Other Tabs, Close Tabs to the Right
  - Duplicate Tab — creates copy of tab right after original
  - Copy Path — copies tab directory path to clipboard
  - Show in Finder — reveals tab directory in Finder
  - Close disabled when only 1 tab remains
  - `TabManager`: `closeOtherTabs()`, `closeTabsToRight()`, `duplicateTab()`
  - `TabBarView`: extracted `syncToActiveTab()` helper, DRY refactor

### Changed
- Version bumped to 0.9.2

### New Files
- `Features/Tabs/TabItem.swift` — single tab data model
- `Features/Tabs/TabManager.swift` — tab collection manager per panel
- `Features/Tabs/TabBarView.swift` — scrollable tab bar for panel
- `Features/Tabs/TabItemView.swift` — single tab button with close action
- `Features/Tabs/TabContextMenu.swift` — right-click menu for tabs

## [Unreleased]

## [0.9.2.5] - 2026-12-05

### Added
- Apply photo EXIF capture dates to filesystem creation dates from the thumbnail gallery.
- Append an English place name and capture date to Finder Comments when a photo contains GPS coordinates.
- Batch-convert selected files with the same extension. Preserve metadata and save beside the source files.

### Changed
- Default Media Info & Convert to the source file’s folder and remember explicitly chosen destinations.
- Return keyboard focus to the next file in the current panel after starting a single conversion.
- Preserve both filesystem dates from EXIF when keeping image metadata in image-to-image conversion.
- Recognize WMA, WMV, and ASF for conversion. Encode Ogg Vorbis with stereo downmix for multichannel sources.

### Fixed
- Keep the progress window frame stable while output arrives.
- Trim whitespace when pasting configuration values.

## [0.9.1] — 2026-10-21

### Changed
- The public version now uses three numeric components; the marketing version is `0.9.1` and the build number is `150`.
- Remote SFTP selections are prepared as local files before starting a native external drag, allowing apps that require file URLs to accept them.
- Recently prepared remote files are reused when a drag is cancelled and tried again.
- Toolbar resource badges now show measured history without startup filler or animated redraws, with clearer labels, calibrated scales, and restrained chart grids.

### Fixed
- Archive entries and remote files can be dragged to external applications, including Finder and Telegram.
- The update checker recognizes `0.9.1` as newer than both legacy `0.9.9.*` releases and the withdrawn `9.9.1` release.

## [0.9.9.8.6] — 2026-10-09

### Changed
- Standardized full action buttons in dialogs, search, multi-rename, and Settings with raised surfaces, dividers, readable labels, and semantic icons.
- Replaced pale orange action icons with saturated blue or purple symbols and updated the button preview in Settings.
- Applied Settings button border, corner, and shadow options to the shared button style.
- Rebuilt About links and dependency rows with clear fonts, distinct icons, and full button targets.

### Fixed
- Prevented copy and scan races, used asynchronous Git status handling, and improved Git availability diagnostics on clean macOS installations.

### Planned
- Context menu enhancements (colored icons) — future enhancement

### Added
- **Multi-Selection (Finder + Total Commander hybrid)**
  - **Cmd+Click** — toggle individual file mark (Finder style)
  - **Shift+Click** — range select from anchor to clicked file (Finder style)
  - **Insert key** — toggle mark and move to next file (Total Commander style)
  - **Num+/Num-** — mark/unmark files by wildcard pattern
  - **Ctrl+A** — mark all files; **Num*** — invert marks
  - All selection modes share the same `markedFiles` set
- **Group Context Menu** — when files are marked, right-click shows batch menu
  - Header with "N items selected" count
  - Available actions: Cut, Copy, Paste, Compress, Share, Show in Finder, Move to Trash
  - Single-file menu shown when no marks present
- **Batch-Aware File Operations**
  - Cut, Copy, Compress, Pack, Share, Reveal in Finder, Delete — all operate on
    marked files when present, fall back to single file otherwise
  - Single-file actions (Open, Rename, Get Info, Duplicate, Quick Look) always
    operate on the clicked file only
- **Multi-File Drag & Drop**
  - Dragging a marked file drags all marked files together
  - `NSItemProvider` with `registerFileRepresentation` for each URL (Finder-compatible)
  - Drag preview shows badge with total count and "and N more" subtitle
- **Selection Status Bar** — bottom bar shows marked count, total size, and disk free space
- **Navigation History** — Back/Forward navigation fully functional
  - Every directory change recorded in `SelectionsHistory`
  - BreadCrumb back arrow, context menu Back/Forward, all wired up
  - `isNavigatingFromHistory` guard prevents history corruption
- **Find Files Close button** — large Close button with Esc shortcut
- **Find Files window follows main app** — `NSPanel` with `.floating` level, `hidesOnDeactivate`
- **Input area border** in Find Files — thin `separatorColor` rounded rectangle around form

### Changed
- **Marked file style** — Total Commander visual style:
  - Dark red text color (`#B30000`), semibold weight, 14pt font (vs 13pt normal)
  - Dark red checkmark icon (11pt) next to file name
  - Status bar indicators in matching dark red
- **Major code refactoring** — split oversized classes into modular components
  - `FindFilesEngine` (826 lines) → 5 files in `FindFiles/Engine/`
  - `ArchiveManager` (480 lines) → 6 files in `Archive/`
  - `PanelsRowView` (332 lines) → coordinator + `PanelDividerView`
  - `FileRow` (347 lines) → FileRow + `DragPreviewView`
  - No file exceeds 410 lines; 66% reduction in largest file
- **Parent entry `...`** — renamed from `..`, bold 14pt font, larger icon, always pinned to top regardless of sort
- **Find Files divider** — compact layout, separator right after input area instead of 50/50 split
- **Swift 6.2 concurrency fixes**
  - `FindFilesArchiveSearcher`: `actor` → `enum` with `static` methods + `ArchiveSearchDelta` return
  - `@concurrent` on all async static methods in `ArchiveExtractor`, `ArchiveRepacker`, `FindFilesArchiveSearcher`
  - `ScannedFileEntry` Sendable struct replaces non-Sendable `URLResourceValues` in async loops
- **README Architecture** — updated to reflect new `Archive/`, `FindFiles/Engine/` directory structure
- **All comments in English** — replaced remaining Russian comments in `ToolTipMod`, `BreadCrumbView`
- **Logging tags updated** — `[FindEngine]` `[ArchiveSearcher]` `[Extractor]` `[Repacker]` `[FormatDetector]`

### Fixed
- **List scroll jump on selection** — removed auto-scroll-to-center behavior; user controls scroll position
- **Back navigation after `...`** — `updatePath()` now records history; BreadCrumb back arrow works
- **Context menu Back/Forward** — implemented (was TODO stub), enabled/disabled based on history state
- **`...` sorting** — parent entry always pinned to top, never participates in sort

### New Files
- `ClickModifiers.swift` — enum for click modifier detection (none/command/shift)
- `MultiSelectionAction.swift` — batch action enum for group operations
- `MultiSelectionContextMenu.swift` — context menu view for multiple selected items
- `MultiSelectionActionsHandler.swift` — coordinator extension for batch action dispatch

### Planned
- Batch rename for marked files
- File preview with Quick Look integration
- Move/Rename operations (F6)

## [0.9.1.1] - 2025-01-28

### Added
- **Finder-Style File Table** — complete visual redesign
  - Clean selection: solid blue fill without borders or rounded corners
  - Standard system fonts (SF Pro) instead of custom styling
  - 16pt icons matching Finder's compact view
  - Zebra stripes using system alternating colors
  - "Alias" terminology for symlinks (matches Finder)
- **New Table Columns**
  - Permissions column: Unix-style (rwxr-xr-x) in monospaced font
  - Owner column: file owner username display
- **Sortable Column Headers**
  - All columns now sortable (Name, Size, Date, Permissions, Owner, Type)
  - Visual sort indicators on all columns (chevrons)
  - Active sort column highlighted with accent color
  - Sticky headers: column headers stay visible during scroll

### Changed
- Column order: Name | Size | Date | Permissions | Owner | Type
- Date format: dd.MM.yyyy HH:mm (European style)
- Size display: "—" for directories, "Alias" for symlinks, "0 KB" for empty files

### Fixed
- Column headers now respond to clicks for sorting (was broken)
- Header dividers no longer intercept click events

### Performance
- Removed verbose logging from sorting and formatting functions
- Split complex SwiftUI views for faster type-checking compilation
- Extracted DropTargetModifier to simplify FileRow body

## [0.9.1] - 2025-01-22

### Added
- **Drag-n-Drop Support** — full drag-and-drop between panels and into directories
  - Drag files/folders from any panel
  - Drop on directories (highlighted on hover with blue border)
  - Drop on panel background (transfers to current directory)
  - macOS HIG-compliant confirmation dialog with Move/Copy/Cancel buttons
  - ESC key cancels operation, Cancel is default button
  - Visual feedback with drop target highlighting
  - Automatic panel refresh after operations
  - Transferable protocol conformance for CustomFile
  - Custom UTType registration (com.senatov.miminavigator.file)
  - DragDropManager coordinator for drag-drop operations
  - FileTransferOperation model for pending transfers
  - FileTransferConfirmationDialog with vibrancy background

### Fixed
- Focus ring on toolbar buttons now uses rounded corners matching button shape
- Removed system's rectangular focus ring via `.focusEffectDisabled()`

## [0.9.0] - 2025-01-15

### Added
- **Total Commander-Style Menu System** — 8 fully structured menu categories
  - Files, Mark, Commands, Net, Show, Configuration, Start, Help
- **macOS 26 Liquid-Glass UI** — authentic Apple design language
  - Ultra-thin material background with gradient overlays
  - Crisp hairline borders with highlight/shadow effects
  - Pixel-perfect rendering with backingScaleFactor awareness
- **Navigation History System** — per-panel history with quick-jump
  - HistoryPopoverView with scrollable history
  - Delete individual history items with swipe gesture
- **File Copy Operation** — F5 hotkey copies to opposite panel
- **FavoritesKit** — reusable Swift Package for Favorites navigation
  - Dynamic library (.dylib) for modular architecture
  - Security-scoped bookmarks support

### Changed
- Modular menu architecture with MenuCategory and MenuItem models
- Compact fonts in tree views for better information density
- Updated app icons with new design

## [0.8.0] - 2024-12-01

### Added
- Two-panel file manager interface with independent navigation
- Custom split view divider with smooth hover effects and drag behavior
- Real-time directory monitoring via dedicated `DualDirectoryScanner` actor
- Favorites & quick access sections with Finder-like grouping
- Comprehensive logging infrastructure using SwiftyBeaver
- Breadcrumb navigation with NSPathControl integration
- Context menus for files and directories
- Keyboard shortcuts for common operations
- Panel focus management with visual feedback
- Security-scoped bookmarks for sandbox compliance
- Hidden files toggle with persistence (⌘.)
- Open With / Get Info functionality (⌘O)
- Animated toolbar buttons with visual feedback
- Auto-scroll to selection

### Fixed
- Panel divider positioning issues on different screen sizes
- File selection state persistence when switching panels
- Memory leaks in directory scanner

### Performance
- Reduced main thread blocking during directory scans
- Optimized file list rendering for thousands of items
- Improved memory usage with lazy loading

## [0.1.0] - 2024-11-20

### Added
- Initial project setup with Xcode 16.1
- Basic dual-panel file browser functionality
- SwiftUI-based interface
- macOS 15.0+ support
- MIT License
- Project documentation (README, CONTRIBUTING, LICENSE)
- GitHub Actions CI/CD pipeline
- Code quality tools integration (SwiftLint, Swift-format, Periphery)

---

## Release Notes Format

Each release should include:
- **Added**: New features and functionality
- **Changed**: Changes in existing functionality
- **Deprecated**: Soon-to-be removed features
- **Removed**: Removed features
- **Fixed**: Bug fixes
- **Security**: Security updates
- **Performance**: Performance improvements

---

[Unreleased]: https://github.com/senatov/MiMiNavigator/compare/v0.9.3.5...HEAD
[0.9.3.5]: https://github.com/senatov/MiMiNavigator/compare/v0.9.3.4...v0.9.3.5
[0.9.3.4]: https://github.com/senatov/MiMiNavigator/compare/v0.9.3.3...v0.9.3.4
[0.9.3.3]: https://github.com/senatov/MiMiNavigator/compare/v0.9.3.0...v0.9.3.3
[0.9.3.0]: https://github.com/senatov/MiMiNavigator/compare/v0.9.2.9...v0.9.3.0
[0.9.2.9]: https://github.com/senatov/MiMiNavigator/compare/v0.9.2.8...v0.9.2.9
[0.9.2.8]: https://github.com/senatov/MiMiNavigator/compare/v0.9.2.7...v0.9.2.8
[0.9.2.7]: https://github.com/senatov/MiMiNavigator/compare/v0.9.2.6...v0.9.2.7
[0.9.2.6]: https://github.com/senatov/MiMiNavigator/compare/v0.9.2.5...v0.9.2.6
[0.9.2.5]: https://github.com/senatov/MiMiNavigator/compare/v0.9.2.4...v0.9.2.5
[0.9.2.4]: https://github.com/senatov/MiMiNavigator/compare/v0.9.2.3...v0.9.2.4
[0.9.2.3]: https://github.com/senatov/MiMiNavigator/compare/v0.9.2.2...v0.9.2.3
[0.9.2.2]: https://github.com/senatov/MiMiNavigator/compare/090a5f36...v0.9.2.2
[0.9.1.6]: https://github.com/senatov/MiMiNavigator/compare/v0.9.1.5...v0.9.1.6
[0.9.1.5]: https://github.com/senatov/MiMiNavigator/compare/v0.9.1.4...v0.9.1.5
[0.9.1.4]: https://github.com/senatov/MiMiNavigator/compare/v0.9.1.3...v0.9.1.4
[0.9.1.3]: https://github.com/senatov/MiMiNavigator/compare/v0.9.1.2...v0.9.1.3
[0.9.1.2]: https://github.com/senatov/MiMiNavigator/compare/v0.9.1...v0.9.1.2
[0.9.9.6.0]: https://github.com/senatov/MiMiNavigator/compare/v0.9.9.5.9...v0.9.9.6.0
[0.9.9.5.9]: https://github.com/senatov/MiMiNavigator/compare/v0.9.9.5.8...v0.9.9.5.9
[0.9.9.5.8]: https://github.com/senatov/MiMiNavigator/compare/v0.9.9.5.7...v0.9.9.5.8
[0.9.9.5.7]: https://github.com/senatov/MiMiNavigator/compare/v0.9.9.5.6...v0.9.9.5.7
[0.9.9.5.6]: https://github.com/senatov/MiMiNavigator/compare/v0.9.9.5.5...v0.9.9.5.6
[0.9.9.5.5]: https://github.com/senatov/MiMiNavigator/compare/v0.9.9.5.4...v0.9.9.5.5
[0.9.9.5.4]: https://github.com/senatov/MiMiNavigator/compare/v0.9.9.5.3...v0.9.9.5.4
[0.9.9.5.3]: https://github.com/senatov/MiMiNavigator/compare/v0.9.9.5.2...v0.9.9.5.3
[0.9.9.5.2]: https://github.com/senatov/MiMiNavigator/compare/v0.9.9.5.1...v0.9.9.5.2
[0.9.9.5.1]: https://github.com/senatov/MiMiNavigator/compare/v0.9.9.5...v0.9.9.5.1
[0.9.9.5]: https://github.com/senatov/MiMiNavigator/compare/v0.9.9.4...v0.9.9.5
[0.9.9.4]: https://github.com/senatov/MiMiNavigator/compare/v0.9.9.3...v0.9.9.4
[0.9.9.3]: https://github.com/senatov/MiMiNavigator/compare/v0.9.9.2...v0.9.9.3
[0.9.9.2]: https://github.com/senatov/MiMiNavigator/compare/v0.9.9.1...v0.9.9.2
[0.9.9.1]: https://github.com/senatov/MiMiNavigator/compare/v0.9.9.0...v0.9.9.1
[0.9.9.0]: https://github.com/senatov/MiMiNavigator/compare/v0.9.8.9...v0.9.9.0
[0.9.8.9]: https://github.com/senatov/MiMiNavigator/compare/v0.9.8.8...v0.9.8.9
[0.9.8.8]: https://github.com/senatov/MiMiNavigator/compare/v0.9.8.6...v0.9.8.8
[0.9.8.6]: https://github.com/senatov/MiMiNavigator/compare/v0.9.8.5...v0.9.8.6
[0.9.8.5]: https://github.com/senatov/MiMiNavigator/compare/v0.9.8.4...v0.9.8.5
[0.9.8.4]: https://github.com/senatov/MiMiNavigator/compare/v0.9.8.3...v0.9.8.4
[0.9.8.3]: https://github.com/senatov/MiMiNavigator/compare/v0.9.8.2...v0.9.8.3
[0.9.8.1]: https://github.com/senatov/MiMiNavigator/compare/v0.9.8...v0.9.8.1
[0.9.8]: https://github.com/senatov/MiMiNavigator/compare/v0.9.7.4.1...v0.9.8
[0.9.7.4]: https://github.com/senatov/MiMiNavigator/compare/v0.9.7.3...v0.9.7.4
[0.9.7]: https://github.com/senatov/MiMiNavigator/compare/v0.9.6...v0.9.7
[0.9.6]: https://github.com/senatov/MiMiNavigator/compare/v0.9.4...v0.9.6
[0.9.4]: https://github.com/senatov/MiMiNavigator/compare/v0.9.3.2...v0.9.4
[0.9.3.2]: https://github.com/senatov/MiMiNavigator/compare/v0.9.3...v0.9.3.2
[0.9.2]: https://github.com/senatov/MiMiNavigator/compare/v0.9.1.1...v0.9.2
[0.9.1.1]: https://github.com/senatov/MiMiNavigator/compare/v0.9.1...v0.9.1.1
[0.9.1]: https://github.com/senatov/MiMiNavigator/compare/v0.9.0...v0.9.1
[0.9.0]: https://github.com/senatov/MiMiNavigator/compare/v0.8.0...v0.9.0
[0.8.0]: https://github.com/senatov/MiMiNavigator/compare/v0.1.0...v0.8.0
[0.1.0]: https://github.com/senatov/MiMiNavigator/releases/tag/v0.1.0
