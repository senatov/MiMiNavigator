# MiMiNavigator v0.9.3.8

Safer archive replacement, clearer panel menus and more reliable directory-size refreshes. Requires macOS 27 or later on Apple silicon.

## Added

- Option-click inspection tools and reorganized archive, sharing and folder commands while preserving the quick action bar.
- Per-format archive verification choices for packed and repacked files.

## Improved

- Directory sizes refresh on filesystem event cadence with updated invalidation and persistence behavior.
- Panel menus keep Paste available, reflect tree-panel state and show the opposite destination directly.

## Fixed

- ZIP, 7z and other supported archives are tested before staged output replaces an existing archive or sources are moved to Trash.
- Quick Compress and Temp-Backup use verified staging; failed checks and cancellation leave originals untouched.
- Binary package verification is isolated from git fsmonitor, and private archive copies are verified without modifying read-only originals.

## Build and diagnostics

- Public MiMiKits synchronized to 4bcb2ece0a31; obsolete local maintenance scripts and duplicate vendor data were retired.

---

# MiMiNavigator v0.9.3.7

Faster large-file operations, a clearer Find Files workspace and reliable history cleanup. Requires macOS 27 or later on Apple silicon.

## Added

- Optional AI error explanations, six panel date-format variants and detailed archive damage reports.

## Improved

- Find Files now has clearer criteria, readable active and inactive selection, stable result columns, full-path details and keyboard/context-menu actions for the complete selection.
- ProgressPanel uses byte-based totals, current-directory status and a shared gradient indicator across file operations, navigation, refresh, startup and updates.
- Large copies and SFTP transfers use single-pass traversal, pipelining, bounded parallelism and adaptive concurrency with cancellation propagation.

## Fixed

- Missing local directories are removed from panel, selection and Search in history before opening; remote servers and transient managed mounts are preserved.
- Independent operations no longer overwrite an active copy’s progress title or status. Free-space reporting matches Disk Utility and `df`.
- Remote breadcrumb history retains scheme and host identity. Read-only sources, immutable flags, stalled trees and incomplete size diagnostics are handled more reliably.
- Volumes opens on the active panel, and long-running progress/notice collections are memory-bounded.

## Build and diagnostics

- Public MiMiKits synchronization, release scripts and regression coverage were updated alongside scanner, memory and file-operation diagnostics.

---

# MiMiNavigator v0.9.3.6

This maintenance release focuses on reopening windows and investigating incomplete folder totals. Requires macOS 27 or later on Apple silicon.

## Changed

- MiMiNavigator now asks macOS to close windows on quit to reduce work when reopening the app.

## Diagnostics

- When a folder total looks incomplete, the log now identifies directories that could not be read and failures to retrieve file sizes.
- Main queue delay reports now include memory and thread monitoring activity. Cloud token storage and temporary file cleanup failures also leave a diagnostic record.

---

# MiMiNavigator v0.9.3.5

Connect to saved servers without freezing the file panels while macOS retrieves credentials. Requires macOS 27 or later on Apple silicon.

## Changed

- See connected, disconnected and failed sessions in the Connections menu. Each server has one action to connect, retry or disconnect.
- Choose a breadcrumb typeface and style in Settings → Colors → BreadCrumb. The live previews follow your selection, with separate size controls for the path, Parent and hover text.
- Open font and color panels near the control you clicked. The window title now highlights the build number.

## Fixed

- Move Keychain access and folder artwork loading off the main thread. Avoid duplicate navigation after connecting and close incomplete SFTP sessions.
- Release media previews when dismissed and prevent a closing progress window from hiding the next operation.
- Keep remembered selections bounded and show valid choices for disabled or custom Find Files filters.

## Diagnostics

- Record main queue delays, run loop activity and connection timings to help investigate intermittent stalls.

---

# MiMiNavigator v0.9.3.4

Distinct file-format icons and a consistent file browser, including the recent improvements from the rebuilt v0.9.3.3. Requires macOS 27 or later on Apple silicon.

## Changed

- Prefer registered macOS document artwork and use format-labelled fallbacks for archives and rare types. Search, thumbnails, preview and drag images use the shared resolver.
- Streamline the README and archive/build guides; remove stale package revisions and distinguish supported archive creation from extraction.

## Also included in recent builds

- Optional external-tool setup on first launch, with a choice to skip. RAR creation uses an independently installed official executable; ZIP and TAR need no Homebrew.
- Open With text and hex inspection, favorite editors and per-mode options.
- Automatic short-video GIF conversion with Supergif, gifski and FFmpeg; refreshed archive tools including LZO.
- Keep file context submenus open during panel refreshes; reduce cache and metadata overhead, improve update and diagnostic handling.

---

# MiMiNavigator v0.9.3.3

Start browsing immediately, even on a shared Mac without administrator rights. Requires macOS 27 or later on Apple silicon.

## Changed

- Launch MiMiNavigator without installing Homebrew or opening Terminal. ZIP and TAR work with macOS tools. Install optional archivers and media tools only when needed.
- Continue without Full Disk Access, or open Settings to review permissions. If macOS stops at the privacy overview, follow the path shown in your system language.

## Fixed

- On shared Macs, tool installation checks Homebrew ownership and lock permissions before starting. If another account manages Homebrew, its owner can run `brew install sevenzip unar`. Then choose Settings → External Tools → Check Tools.
- Returning to MiMiNavigator no longer switches System Settings to a different privacy pane.
- The updater and menu diagnostics use account-specific logs. Temporary cleanup skips files owned by other users. If you cannot update a shared copy, install the app in your own `~/Applications` folder.
- Tool checks now read output while commands run, preventing stalls on large responses.

---

# MiMiNavigator v0.9.3.0

Right-click a file to collect it on the Shelf, edit its attributes or see which programs have it open.

## Added

- Collect files from several folders with Add to Shelf, then copy or move them together.
- Edit file attributes for one file or a selection. Apply Finder tags and check which programs have files open from the context menu.
- Choose window materials and adjust the background tint in General settings.

## Changed

- The local context menu puts common actions in a compact top row. Smaller icons keep their full click targets.
- New tabs open at Home in List view by default. Restoring tabs checks disk and folder access first.
- Archive extraction stages files before placing them in the destination to avoid overwriting existing items.

## Fixed

- Programs Using This File opens directly in a single sheet. Refreshing the results keeps the sheet open. Watching the temporary folder no longer triggers repeated refreshes from the app’s own logs.
- The window border follows the toolbar as it appears and resizes. Hovering over a folder in the path now shows the whole raised button and its shadow.
- File panels follow tab changes more reliably. Date sorting respects the minute displayed in the panel.

---

# MiMiNavigator v0.9.2.9

Check the destination before you drop a file. The folder under the pointer stands out without shifting the list.

## Changed

- Drag a file over a folder in List view to see a raised outline, a larger folder name and icon. The rows stay in place. Reduce Motion turns off the animation.
- Hover and release now use the same panel and folder, including after scrolling or when both panels show the same directory.

## Fixed

- Starting a drag on empty space no longer picks up the previous selection. Cancelling a drag no longer starts a transfer.
- Long drags stay active, and cleanup from an earlier drag cannot clear the next one.
- Drops into the source folder itself or one of its descendants are rejected. Closing the confirmation sheet clears the pending operation.
- Updated the bundled rename filter to preserve joined emoji when cleaning up filenames.

## Also included since the December 13 rebuild of v0.9.2.8

- Tree view keeps expanded branches open during refresh. Folder disclosure and row selection work independently, and icons follow the row density.
- Right-click a file to act on it or a marked group. Colored menu icons distinguish transfer directions. Right-click the background to create a file or folder or save clipboard text or an image.
- F2 and Multi-Rename trim spaces around dots and remove invisible noise before checking for duplicate names.
- Network device profiles show when and where a device was seen, saved connections and previously opened folders. Export a profile as JSON or match it against an existing Nmap XML inventory. Closing the discovery window stops new discovery work.

---

# MiMiNavigator v0.9.2.8

This release improves SFTP navigation, update prompts and live resource monitoring.

## Added

- Click **Memory** or **Threads** to open **Advanced Diagnostics**. Live readings include CPU, memory, child processes, directory watchers, SFTP sessions and file cache counts for each panel.
- Choose 16, 20 or 24 pt file icons in Settings and customize the Parent control.

## Changed

- The window title groups the build number with the version and shows the build date. Long filenames keep their endings visible.
- MiMiNavigator checks for updates at launch and every two hours. Decline an update to pause prompts until the next launch.

## Fixed

- SFTP directory links open in the originating panel. When a saved remote connection is unavailable, the panel can return to a previous local folder.
- Panel messages distinguish empty folders, access errors, unavailable servers and filters with no matches.
- Git status checks avoid starting background file monitors. Shutdown now cleans up app-owned helper processes.

---

# MiMiNavigator v0.9.2.7

Find Files displays results reliably across repeated searches and releases the results when the window closes.

## New since the December 10 rebuild of v0.9.2.6

- Find Files uses the system table appearance for rows and selection. **Autofit** still fits the columns on demand.
- Closing Find Files dismantles its hosted content and clears the search results. Five consecutive searches with 1,200 results each confirmed that the model and result buffers were released after each close and the window reopened in the same Debug process.

## Also included since the original v0.9.2.6 release

The December 10 rebuild already included these changes.

- **Remote storage.** Connect to HTTPS WebDAV servers to browse and transfer files, create folders, and rename items. Use S3-compatible storage to browse and copy objects. S3 uploads protect existing objects and support files up to 5 GB.
- **Network monitoring and connections.** View the LibreNMS status and last poll time for matching devices in Network Neighborhood. Connect to Server loads saved credentials in the background.
- **Navigation and updates.** Resolve directory URLs before scanning, including folders managed by OneDrive. Use the update-specific cleanup path when replacing the running app.
- **Drag and drop.** Drag marked files from the file panel to another app while keeping the marks visible in MiMiNavigator.
- **Window lifetime.** Closing Find Files cancels active searches. Settings, About, Find Files and its Results Window, Media Info, and file-operation diagnostics close after 15 minutes of inactivity. Active searches, playback, conversion, and dialogs defer closing. Media Info releases its preview resources on close. Debug logs report hidden window identities and check object lifetimes.
- **Cleanup.** SQLite errors stop the scan at its last saved checkpoint. The final snapshot and file index are saved together, and optional cache write failures are logged.
- **Documentation.** The network roadmap records the remaining NFS, FTPS, SMB diagnostics, and Backblaze B2 work. Live WebDAV and S3 server verification remains open.

## Compatibility and installation

Requires macOS 27 or later and Apple silicon. Open the DMG and drag MiMiNavigator to Applications.

[Changes since the December 10 rebuild](https://github.com/senatov/MiMiNavigator/compare/v0.9.2.6...v0.9.2.7) · [Changes since the original v0.9.2.6 release](https://github.com/senatov/MiMiNavigator/compare/b5fc9269...v0.9.2.7)

---

# MiMiNavigator v0.9.2.6

This release updates first-run settings, keeps Google Drive credentials out of the installer, and releases rebuildable memory automatically.

## New since the December 8 rebuild of v0.9.2.5

- A fresh installation starts with updated colors, panel and column layouts, toolbar buttons, shortcuts, preview rules, and resource graph settings. Existing installations retain their saved settings.
- Google Drive Share+Link starts without OAuth credentials in a fresh user profile. Configure them in **Settings → Cloud Share+Link**. Existing local credentials remain available, and the release build checks that no Google Drive OAuth credentials file is bundled.
- MiMiNavigator clears rebuildable directory, size, archive inspection, and icon caches when macOS reports memory pressure, after idle time, or when the main window is minimized. Collapsing a whole branch in Tree view also releases that branch’s cached listings.
- The bundled Telegram animation renderer builds with the selected Xcode compiler and SDK. Switching Xcode versions no longer reuses a CMake cache that points to the old toolchain.

## Also included since the original December 5 release of v0.9.2.5

The December 8 rebuild already included these changes.

- **Photo metadata.** Apply EXIF capture time to both file dates, see outcomes by filename, and undo eligible date and Finder comment changes during the same app session.
- **Navigation and appearance.** Reopen eligible local folders with validated recent directory listings and their last view mode. Sort in Preview using the configured panel controls. Customize individual toolbar icon colors and choose colors, typography, and sampling intervals for the memory and thread graphs.
- **File operations and reliability.** Search results report items macOS refused to move to Trash. Closing the last main window quits the app, and Git badges use a double-click to open Git clients. Find Files shares file-panel tab styling and records input diagnostics when enabled. On-device Cleanup review limits model requests, handles cancellation, and keeps reusable verdicts if the model becomes unavailable.
- **Build and release.** Updated the vendored SSH/SFTP dependency, pinned private MiMiKits rebuilds to a recorded source commit, and improved DMG window styling and release preflight.

## Compatibility and installation

Requires macOS 27 or later and Apple silicon. Open the DMG and drag MiMiNavigator to Applications.

[Photo metadata guide](https://github.com/senatov/MiMiNavigator/blob/v0.9.2.6/GUI/Docs/Photo_Metadata.md) · [Changes since the December 8 rebuild](https://github.com/senatov/MiMiNavigator/compare/v0.9.2.5...v0.9.2.6) · [Changes since the original December 5 build](https://github.com/senatov/MiMiNavigator/compare/77f3ffd9...v0.9.2.6)

---

# MiMiNavigator v0.9.2.5

Restore photo creation dates from EXIF, add English GPS locations to Finder Comments, and batch-convert photos with metadata on macOS. This recap covers both releases since v0.9.2.3.

## Highlights

- In the thumbnail gallery, select photos and choose **Apply Photo Metadata** from the right-click menu to set filesystem creation dates from EXIF. The command also works without GPS and reports dates that already match or are missing.
- With GPS and a capture date, the gallery adds an English place name and short date to Finder Get Info → Comments. It keeps existing text and avoids duplicate lines.
- Select files with the same extension and choose **Convert Selected Media…** to convert them in one batch. Results are saved beside their originals and metadata preservation is always enabled.
- When keeping image metadata, image-to-image conversion sets both the new file’s creation and modification dates to its EXIF capture time.

## Improvements since v0.9.2.4

- In Media Info & Convert, **Same as Source** is the default output folder. The app remembers a folder explicitly chosen through **Choose Folder…**.
- Pressing **Convert** returns keyboard focus to the file panel and selects the next file in the current list order.
- Convert WMA audio and WMV/ASF video with FFmpeg. Ogg Vorbis output uses the Vorbis encoder and converts multichannel sound to stereo.
- Keep the progress window frame steady while output arrives and trim whitespace from pasted configuration values.

## Improvements since v0.9.2.3 included in v0.9.2.4

- Load local and cloud photo thumbnails in the background. Show capture dates and GPS links as metadata becomes available.
- Choose Apple Maps, Google Maps, Google Earth (Web), or OpenStreetMap for the photo gallery globe.
- Use **Open in Other Panel** to reveal a file in its folder in the opposite panel. Use F2 to rename a selected thumbnail in place.
- Add framed thumbnails and keep the grid steady while thumbnails load or resize.

## Compatibility and installation

- Requires macOS 27 or later and Apple silicon. Open the DMG and drag MiMiNavigator to Applications.

[Photo EXIF metadata and batch conversion guide](https://github.com/senatov/MiMiNavigator/blob/v0.9.2.5/GUI/Docs/Photo_Metadata.md) · [Full changes since v0.9.2.3](https://github.com/senatov/MiMiNavigator/compare/v0.9.2.3...v0.9.2.5)

---

# MiMiNavigator v0.9.2.4

Thumbnail view handles cloud photos more reliably and adds capture dates and map links without delaying the preview.

## Highlights

- OneDrive and other macOS File Provider images are read in the background. The grid keeps its layout while previews load, and existing thumbnails stay visible while you resize them.
- Thumbnails have a subtle shadow and Liquid Glass frame. Photo dates and GPS links appear after the image is ready. Click the globe to open the photo location in Apple Maps, Google Maps, Google Earth (Web), or OpenStreetMap. Choose your provider in Settings → Panels → Thumbnail map.
- Press F2 in thumbnail view to rename the selected file. Open in Other Panel opens the containing folder in the opposite panel and selects the file.

Requires macOS 27 or later and Apple silicon. Open the DMG and drag MiMiNavigator to Applications.

[Changes since v0.9.2.3](https://github.com/senatov/MiMiNavigator/compare/v0.9.2.3...v0.9.2.4)

---

# MiMiNavigator v0.9.2.3

Choose how file sorting appears in Settings → Panels. Both options have previews.

- **Column Headers** keeps the familiar sortable table and adjustable columns. It remains the default, with a clearer active column and larger arrow click targets.
- **Sort Menu** puts name, modification date, extension, size, and direction in the Parent strip. Thumbnail view also uses this menu.
- Click the Parent strip to go up a folder. Live memory and thread readings fit inside their charts, and secondary toolbar commands move into a menu when the window narrows.

Requires macOS 27 or later and Apple silicon. Open the DMG and drag MiMiNavigator to Applications.

[Changes since v0.9.2.2](https://github.com/senatov/MiMiNavigator/compare/v0.9.2.2...v0.9.2.3)

---

# MiMiNavigator v0.9.2.2

This update expands archive support and improves tabs, volume navigation, and file-operation feedback.

- Browse, extract, and create CBZ comic archives. Open ARC and ZOO archives with Homebrew's `unar`. RAR extraction supports `unrar`, `unar`, and 7-Zip. RAR creation uses the separately installed RARLAB command-line tool.
- Use a more compact bottom tab strip, choose tab fonts and appearance, and restore the previous column widths after a manual Auto Fit.
- See volume capacity and filesystem details, eject eligible volumes, and try the experimental Kindle Documents and Android SFTP shortcuts.
- Set when routine file operations ask for confirmation. Deletion previews show where items are, how many are selected, and whether their size is still being measured.
- Automatic Cleanup skips the home Music library and Apple TV libraries.

Requires macOS 27 or later and Apple silicon. Open the DMG and drag MiMiNavigator to Applications.

[Supported archive formats](https://github.com/senatov/MiMiNavigator/blob/v0.9.2.2/GUI/Docs/Supported_Archive_Formats.md) · [Changes since the original v0.9.2.1 build](https://github.com/senatov/MiMiNavigator/compare/090a5f36...v0.9.2.2)

---

# MiMiNavigator v0.9.2.1

This update improves remote file handling, first-run setup on shared Macs, and navigation in the two panels.

## Improvements since the published v0.9.2.0 build

- Copy and move files within one SFTP server or between connected SFTP servers. Remote uploads are verified before the destination is published.
- Drag SFTP files and folders from the list to Finder and other file destinations as real downloaded content instead of remote path text.
- Keep ordinary named folders visible when dotfiles are hidden, even if Finder has set a hidden attribute. Show and hide dotfiles consistently during scans and live updates.
- Follow panel history in order with Back and Forward, enlarge navigation controls, and simplify connection and other menu actions with clearer icons and disabled states.
- Avoid redundant directory publications and column measurements when scanned content has not changed.
- Respect the owner of an existing Homebrew prefix during first-run tool installation, give standard users actionable guidance, and write installation logs under `/tmp`.
- Store the single-instance lock in each user's own temporary directory so another account's lock does not prevent startup.

## Compatibility and installation

- Requires macOS 27 or newer and Apple silicon. [v0.9.1.2](https://github.com/senatov/MiMiNavigator/releases/tag/v0.9.1.2) remains the final macOS 26-compatible release.
- Open the DMG and drag MiMiNavigator to Applications. First-run command-line setup may require help from an administrator or the Homebrew prefix owner.

## Validation

- ScannerKit tests, the Debug build, and a source-free build against the rebuilt MiMiKits binaries passed. Live SFTP drag-and-drop on the reporting Mac remains to be checked.
- The release pipeline verifies the signed bundle, notarized DMG, stapled ticket, and Gatekeeper assessment before publishing.

**Full Changelog**: https://github.com/senatov/MiMiNavigator/compare/v0.9.2.0...v0.9.2.1

---

# MiMiNavigator v0.9.2.0

This release adds optional Cloudflare R2 media sharing and reduces unnecessary work when switching tabs or returning to the app.

## Improvements since v0.9.1.9

- Upload image, video, and audio files to a configured public Cloudflare R2 bucket and copy the direct public URL after the upload succeeds. R2 starts disabled and requires your own bucket and S3 credentials.
- Enable Google Drive, Dropbox, and Cloudflare R2 independently in Cloud Share+Link. Turning a provider off keeps its credentials and previously shared files.
- Make the active tab easier to identify, shorten tab transitions, and update the default appearance, toolbar, shortcuts, and Full Disk Access onboarding action.
- Coalesce repeated panel refreshes on app activation, delay scans for fresh cached tabs during rapid switches, and avoid repeating unchanged automatic column measurements.

## Compatibility and installation

- Requires macOS 27 or newer and Apple silicon. [v0.9.1.2](https://github.com/senatov/MiMiNavigator/releases/tag/v0.9.1.2) remains the final macOS 26-compatible release.
- Open the DMG and drag MiMiNavigator to Applications.
- R2 links are public while the bucket and uploaded object remain public; remove the object or disable public access to revoke one.

## Validation

- The release pipeline verifies the signed bundle, notarized DMG, stapled ticket, and Gatekeeper assessment before publishing.

**Full Changelog**: https://github.com/senatov/MiMiNavigator/compare/v0.9.1.9...v0.9.2.0

---

# MiMiNavigator v0.9.1.9

This release improves SFTP navigation and makes remote file transfers safer.

## Improvements since v0.9.1.8

- Keep the two SFTP panels independent when navigating and refreshing folders, and use each panel's own connection to open remote files.
- Restore remote-to-remote copy and move between directories, including the reported Belege and UMTAUSCH paths.
- Open remote PDFs by double-clicking or pressing Enter after downloading them to a unique temporary location.
- Transfer SFTP files in bounded chunks. Upload to a temporary remote name, verify its size, and publish it only after completion. Preserve an existing destination if upload fails, and delete a moved source only after the destination succeeds.
- Require unit tests in CI while keeping UI tests advisory pending a reliable hosted remote fixture.

## Compatibility and installation

- Requires macOS 27 or newer and Apple silicon. [v0.9.1.2](https://github.com/senatov/MiMiNavigator/releases/tag/v0.9.1.2) remains the final macOS 26-compatible release.
- Open the DMG and drag MiMiNavigator to Applications.

## Validation

- Debug build and unit tests were run with Xcode 27.3 on macOS 27. The release pipeline verifies the signed bundle, notarized DMG, stapled ticket, and Gatekeeper assessment before publishing.

**Full Changelog**: https://github.com/senatov/MiMiNavigator/compare/v0.9.1.8...v0.9.1.9

---

# MiMiNavigator v0.9.1.8

This release improves Telegram sticker conversion and refreshes the About window.

## Improvements since v0.9.1.7

- Render animated Telegram `.tgs` stickers and Lottie JSON with the bundled TelegramMessenger/rlottie engine. Export GIF, first-frame PNG, MP4, or WebM without installing Python or python-lottie.
- Keep FFmpeg as the output encoder and show a clear error if the bundled renderer is missing.
- Add rlottie and cwebp to the dependency inventory, update resolved Swift package versions, and remove the obsolete python-lottie setup requirement.
- Use the standard macOS system font with restrained color accents in About; remove duplicate architecture text and an outdated Swift version label.

## Compatibility and installation

- Requires macOS 27 or newer and Apple silicon. [v0.9.1.2](https://github.com/senatov/MiMiNavigator/releases/tag/v0.9.1.2) remains the final macOS 26-compatible release.
- Users of v0.9.1.2 must install a macOS 27 release manually before later updates can use the OS-aware feed.
- Open the DMG and drag MiMiNavigator to Applications. FFmpeg remains required for TGS output encoding; static WebP encoding requires cwebp.

## Validation

- The bundled renderer was built for arm64 and a compressed Lottie test animation was rendered to PNG and GIF.
- The release pipeline verifies the signed bundle, notarized DMG, stapled ticket, and Gatekeeper assessment before publishing.

**Full Changelog**: https://github.com/senatov/MiMiNavigator/compare/v0.9.1.7...v0.9.1.8

---

# MiMiNavigator v0.9.1.7

This release adds safer review and broader developer-cache discovery to Cleanup.

## Improvements since v0.9.1.6

- List large Xcode and package-manager caches only after 180 days without changes and above 100 MB; active Xcode indexes, source trees, and any cache containing an excluded or unreadable path are not offered.
- Check open paths for processes belonging to the current user immediately before moving selected items to Trash. If the check finds an open file or cannot complete, Cleanup leaves the selection untouched.
- Label sensitive, stale, duplicate, and review-first candidates so the reason for extra care is visible in the list.
- Report locations skipped by access and metadata-reading failures in the scan status.

## Compatibility and installation

- Requires macOS 27 or newer and Apple silicon. [v0.9.1.2](https://github.com/senatov/MiMiNavigator/releases/tag/v0.9.1.2) remains the final macOS 26-compatible release.
- Users of v0.9.1.2 must install a macOS 27 release manually before later updates can use the OS-aware feed.
- Open the DMG and drag MiMiNavigator to Applications.

## Validation

- The Debug build passed on macOS 27. Automated tests were not run for this release preparation.
- The release pipeline verifies the signed bundle, notarized DMG, stapled ticket, and Gatekeeper assessment before publishing.

**Full Changelog**: https://github.com/senatov/MiMiNavigator/compare/v0.9.1.6...v0.9.1.7

---

# MiMiNavigator v0.9.1.6

This release improves copy and delete feedback for removable volumes.

## Improvements since v0.9.1.5

- Keep the progress window centered at a readable width and show the current file path, destination, and per-file results.
- Build destination directory trees in the background and check whether files still missing at the destination can fit before starting a copy, including retries after an interrupted or incomplete copy.
- Explain when the volume is too full to move deleted items to Trash and how to free space while keeping deleted items recoverable.

## Compatibility and installation

- Requires macOS 27 or newer and Apple silicon. [v0.9.1.2](https://github.com/senatov/MiMiNavigator/releases/tag/v0.9.1.2) remains the final macOS 26-compatible release.
- Users of v0.9.1.2 must install a macOS 27 release manually before later updates can use the OS-aware feed.
- Open the DMG and drag MiMiNavigator to Applications.

## Validation

- The Debug build passed on macOS 27.
- The release pipeline verifies the signed bundle, notarized DMG, stapled ticket, and Gatekeeper assessment before publishing.

**Full Changelog**: https://github.com/senatov/MiMiNavigator/compare/v0.9.1.5...v0.9.1.6

---

# MiMiNavigator v0.9.1.5

This release adds automatic, review-first cleanup assistance to Find Files.

## Improvements since v0.9.1.4

- Add a dedicated Cleanup tab. The background scan starts with MiMiNavigator, waits until the app is out of focus and system load and thermal conditions are low, and revisits eligible locations without a manual start.
- Inspect the home directory and writable local volumes for exact file and leaf-folder duplicates, old installers, temporary files, and old empty folders. Compare file contents across eligible local volumes. Exclude system and cloud locations, development projects, virtual environments, and Time Machine destinations.
- Identify old PID files for processes that are no longer running. When Apple Intelligence is available, use its on-device Foundation Models API to review possible leftovers from uninstalled applications; unavailable models leave this category unclassified.
- Store directory checkpoints, file metadata, content hashes, candidate snapshots, and AI verdicts in SQLite so scans can resume after a restart and avoid repeated work.
- Keep deletion manual: review and mark individual items or duplicate groups, retain at least one copy in every group, and recheck candidate contents and conditions immediately before moving selected items to Trash.

## Compatibility and installation

- Requires macOS 27 or newer and Apple silicon. [v0.9.1.2](https://github.com/senatov/MiMiNavigator/releases/tag/v0.9.1.2) remains the final macOS 26-compatible release.
- Users of v0.9.1.2 must install a macOS 27 release manually before later updates can use the OS-aware feed.
- Open the DMG and drag MiMiNavigator to Applications.

## Validation

- The Debug build and focused tests for scan resumption, cross-root indexing, changed-duplicate rejection, and cleanup exclusions passed on macOS 27.
- The Cleanup tab and automatic startup were checked in the running Debug app. Apple Intelligence reported `modelNotReady` on the validation Mac, so a live model verdict could not be exercised; deterministic cleanup categories remain available.
- The release pipeline verifies the signed bundle, notarized DMG, stapled ticket, and Gatekeeper assessment before publishing.

**Full Changelog**: https://github.com/senatov/MiMiNavigator/compare/v0.9.1.4...v0.9.1.5

---

# MiMiNavigator v0.9.1.4

This update refines the main-window titlebar on macOS 27 or newer.

## Highlights

- Bring the titlebar closer to Safari's compact proportions with a shorter native toolbar and smaller app title.
- Group actions in consistent capsules with thin dividers and centered, accessible button hit areas.
- Keep the optional icon-and-text toolbar presentation while tightening icon-only spacing.

## Compatibility and installation

- Requires macOS 27 or newer and Apple silicon. [v0.9.1.2](https://github.com/senatov/MiMiNavigator/releases/tag/v0.9.1.2) remains the final macOS 26-compatible release.
- Users of v0.9.1.2 must install a macOS 27 release manually before later updates can use the OS-aware feed.
- Open the DMG and drag MiMiNavigator to Applications.

## Validation

- The Debug build passed on macOS 27. The titlebar was inspected in the running app, and the Hidden Files action was exercised and restored.
- The release pipeline verifies the signed bundle, notarized DMG, stapled ticket, and Gatekeeper assessment before publishing.

**Full Changelog**: https://github.com/senatov/MiMiNavigator/compare/v0.9.1.3...v0.9.1.4
