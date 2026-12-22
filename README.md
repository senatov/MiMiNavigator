<h1 align="center">
  <br>
  <img src="GUI/Assets.xcassets/AppIcon.appiconset/120.png" alt="MiMiNavigator" width="96">
  <br>
  MiMiNavigator
  <br>
</h1>

<h4 align="center">A native dual-panel file manager for macOS</h4>

<p align="center">
  <img src="https://img.shields.io/badge/development-macOS_27+-black?logo=apple&logoColor=white" alt="Development requires macOS 27+">
  <img src="https://img.shields.io/badge/Swift-6.4-F05138?logo=swift&logoColor=white" alt="Swift 6.4">
  <img src="https://img.shields.io/badge/License-AGPL--3.0-blue" alt="AGPL-3.0">
  <a href="https://github.com/senatov/MiMiNavigator/releases/latest"><img src="https://img.shields.io/github/v/release/senatov/MiMiNavigator?filter=v*" alt="Latest MiMiNavigator release"></a>
</p>

<p align="center">
  <a href="#what-it-does">What it does</a> ·
  <a href="#screenshots">Screenshots</a> ·
  <a href="#install">Install</a> ·
  <a href="#comparison-and-synchronization">Compare &amp; sync</a> ·
  <a href="#build-from-source">Build</a> ·
  <a href="CHANGELOG.md">Changelog</a>
</p>

---

> **macOS 26 support ends with [v0.9.1.2](https://github.com/senatov/MiMiNavigator/releases/tag/v0.9.1.2). This is the last release that runs on macOS 26. v0.9.1.3 and newer require macOS 27 or newer.**

The in-app updater checks the downloaded application's declared minimum macOS version before replacing an existing installation. The update feed keeps older clients on the final compatible release; the Homebrew installer checks the host version before installing a macOS 27 release. Direct DMG copying uses Finder, which does not run MiMiNavigator's installer check; verify the release's stated requirement before dragging the app to Applications.

The already published v0.9.1.2 updater does not report the host OS. For safety, it will not automatically offer the first macOS 27-only release, even on a Mac already running macOS 27. Install that first release manually from the download page; subsequent updates will use the OS-aware feed.

MiMiNavigator brings the practical two-panel workflow of Total Commander and Norton Commander to macOS. It keeps the source and destination visible, remembers your tabs and views, and handles everyday file work without a pile of Finder windows.

It is free, open source, built with SwiftUI, signed, and notarized.

> **Under active development.** Features and interface details may still change.

The menu bar icon is checked after startup and when the application becomes active. If its window geometry remains invalid, MiMiNavigator attempts one recreation per launch. `[MenuBar]` logs record the delayed checks and any unresolved layout failure.

## What it does

### Two-panel file work

Browse two locations side by side and copy, move, rename, organize, or inspect files with the keyboard or mouse. Tabs, paths, history, selections, and List, Preview, or Tree views remain available between sessions. Bottom tabs now read as attached folder sheets, while the Commander action bar keeps light native typography and crisp press feedback. Preview temporarily occupies the inactive file panel and follows the selection in the working panel; its context menu can move it to the other side. Text previews retain their search query between sessions, build a temporary in-memory index for the current file, highlight every live match, distinguish the active result, and provide previous/next navigation with an N-of-M counter. Known formats choose Quick Look, text, or binary display automatically, while remembered extension rules are editable in Settings → Preview. Preview and Settings searches ignore capitalization and whitespace; Settings indexes individual option names and opens the matching section.

Right-click a file and choose **Open With → View as Text** or **View as Hex** for read-only inspection. In **Settings → Preview → Open With editors**, add favorite apps once and check **Text**, **Hex**, or both for each app. Editors receive the original by default. Expand an editor to configure each mode separately. For an editor that accepts mode switches, enter its launch arguments separated by `|`. MiMiNavigator appends the file path. Remote files open as local downloads. **Temporary copy** opens a UTF-8 rendering or a hex dump in a text editor such as Zed. Changes to these copies do not update the source.

**Drag and drop.** Drag from a filename or thumbnail. In List view the destination folder rises under the pointer while the other rows stay in place. Check the highlighted folder, then release to choose Copy or Move. Press Esc to cancel. The Parent button takes a drop one level up. Reduce Motion keeps the highlight without the animation.

**Right-click actions.** Right-click within a marked group to act on the group, or outside it to act on the clicked item. Use the background menu to create a folder or file or save clipboard text or an image. In Tree view, use the disclosure arrow to expand a folder independently of row selection.

File operations report concise animated messages in the active window. The Pre-Release rivet opens a scrollable, numbered history of the 32 most recent notices, including timestamps and available source and destination paths; this history survives application restarts and follows the colors selected in Settings.

Error banners offer an explicit **Report** action. MiMiNavigator prepares a short comment describing the error and circumstances, removes common personal identifiers and secrets, and lets the user review and edit it. The app then copies the comment and opens and fills the Blogger comment form in Safari; if browser automation is unavailable, the copied text can be pasted manually. Only the user can click Publish.

Breadcrumbs emphasize the current folder. Hovering expands a segment to its full name with a spring animation, extra spacing, and a raised glass button surface; neighboring segments move aside. Right-click a local or mounted-folder segment to copy its path, open it in the other panel or a new tab, or browse its subfolders in an on-demand chooser. These additional navigation actions are not offered inside virtual archives or protocol-based remote paths.

Thumbnail mode fits each complete image proportionally within the selected size, including upscaling small images. Selection outlines follow the image with a small inset instead of filling wide empty cells. Long filenames are shortened in the middle and expand into complete multiline labels when selected.

Explicitly invoking an auxiliary window again replaces its previous presentation, including a hidden or minimized instance, with fresh content for the current action. This applies to search, multi-rename, archive creation, history, favorites, settings, connection and network windows, toolbar customization, media information, About, and Feedback. Saved window geometry is retained; clicking the main window does not trigger this replacement.

In List view, right-click a column header to choose Name, Date Modified, Size, Kind, Permissions, Owner, Count, Created, Last Open, Added, Group, Version, Comments, and Tags. The optional Finder columns read local metadata: Last Open uses Spotlight's last-used date, Version and Comments use Finder metadata, and Tags use Finder labels. A blank optional value means macOS has no value for that file. Columns can be sorted, and newly enabled columns fit their content automatically. Remote entries show only metadata their server provides.

### Find and clean safely

Search by name, content, size, or date, including inside archives. Focused presets help find large forgotten files, empty folders, and recognizable leftovers from removed applications. Results remain actionable, so several items can be reviewed and processed together.

**MiMiNavigator uses the appropriate recoverable deletion path whenever one is available.** Local files go to the macOS Trash, while File Provider locations such as OneDrive use Finder-compatible recycling so the provider can move items to its remote recycle bin. Protocol-based remote servers that do not expose a trash facility may delete items directly after the normal MiMiNavigator confirmation.

### Batch rename and archives

F2 and Multi-Rename clean up proposed names before checking conflicts. For example, `Report . pdf` becomes `Report.pdf`. Spaces inside a name and joined emoji are preserved. Review the preview if two proposals become identical.

Rename groups of files with masks, counters, replacements, case conversion, and a live conflict preview. Archives behave like virtual folders: browse them, search them, copy files in or out, and save changes on exit for formats that support repacking.

Right-click local items and choose **Create Archive**. The last confirmed format comes first, followed by the default from Settings → Archives when different. Each choice opens a dialog to review the destination, name, compression level and password where supported. Originals are kept unless you opt to remove them. Single-file streams such as Gzip appear only for one file. Use **Extract Archive** for unpacking. Install `lzop` with `brew install lzop` for both .lzo and .tar.lzo. Check **Settings → External Tools** for the installation status of lzop, RAR and UnRAR.

More than 50 formats are supported, including ZIP, CBZ, RAR, 7Z, TAR, DMG, PKG, ISO, Java/Android packages, disk images, and legacy formats. ZIP, CBZ, and the TAR family use macOS tools. Homebrew’s `unar` opens ARC and ZOO, and `sevenzip` handles many other formats. RAR creation requires [RARLAB’s `rar`](https://www.rarlab.com/download.htm). MiMiNavigator looks for independently installed `rar` and `unrar` in `~/.local/bin`, `/opt/homebrew/bin` and `/usr/local/bin`. Extraction can also use `unar` or 7-Zip.

### Remote, cloud, and media

Open a device profile in Network Neighborhood to compare current and cached observations, saved connections and folder history. **Export JSON…** saves the profile. **Import Inventory XML…** matches the device against an existing Nmap report by address or MAC. Import reads a local file without starting a scan.

Open SFTP and FTP servers in a panel, discover SMB and AFP shares on the local network, and use cloud drives mounted by macOS or their provider applications. New files and folders can be created directly in writable local, SFTP, FTP, and SMB locations. Google Drive and Dropbox can also publish selected items and create shareable links.

To open a WebDAV directory, select **WebDAV** in **Connect to Server** or paste the server’s HTTPS WebDAV URL into the **Host** field. Enter the server username and password or app password. Use the connected panel to browse, transfer, create, and rename files and folders according to the server’s permissions.

For S3-compatible storage, select **S3** in **Connect to Server**. Enter the HTTPS endpoint host, the signing region, an existing bucket as `/bucket` or `/bucket/prefix`, and the access key ID and secret. **Keep** stores the secret in macOS Keychain. For an Amazon S3 bucket in US East (N. Virginia), use `s3.us-east-1.amazonaws.com` and `us-east-1`. The client uses path-style requests with Signature Version 4.

An S3 panel supports browsing and copying objects and prefixes. Uploads use conditional writes to protect existing objects. A compatible endpoint must support `ListObjectsV2` and conditional `PutObject`. Individual uploads are limited to 5 GB. Empty local directories have no S3 object to upload. If an object and a prefix have the same display name, the panel shows the prefix. This version uses access key pairs without session tokens and supports copying only.

Copy and move files between SFTP directories or connected servers. Dragging an SFTP file or folder from the list into Finder supplies the downloaded content when Finder accepts the drop. The hidden-files toggle hides dotfiles; ordinary named folders remain visible even if Finder marks them hidden.

File icons appear before optional archive-header and file-type inspection runs in the background. ZIP uses the cabinet-style archive artwork, DMG uses a dedicated installable disk-image symbol, and clamp, package, and encrypted families retain their own artwork; encryption overrides the format-specific icon. Icon inspection skips CloudStorage, iCloud Drive, and dataless placeholders to avoid downloading cloud files merely to choose an icon; these items retain their standard icons.

System document and application icons are normalized once into a Retina row-sized bitmap, removing excessive transparent padding before the result enters the bounded in-memory icon cache. This keeps 16-point list icons visually consistent without recurring rendering or database I/O.

Dragging files from an archive root onto `Parent` always resolves to the real directory containing the archive, never its private extraction directory. Copy exports the file there; Move also removes it from the extracted archive contents and marks the archive dirty so the normal repack confirmation appears on exit.

Archive dirty tracking canonicalizes macOS firmlink paths such as `/var` and `/private/var`, and the filesystem snapshot treats removed entries as modifications. Moving an item out of an archive therefore remains detectable even after its temporary source no longer exists.

ArchiveKit owns archive sessions and extracts every archive, including nested archives, into a separate `/tmp/MiMiNavigator_archives/<UUID>` directory. Closing or repacking a level removes its UUID directory directly without using Trash; nested navigation restores the enclosing archive session.

Media files can be previewed, inspected, and converted from the same workflow. Optional tools such as FFmpeg, Supergif and gifski extend the available conversion formats. When FFmpeg is installed, the icon grid and Preview pane can show still frames for WebM, MKV, AVI, FLV, WMV, and TS videos that lack a system Quick Look thumbnail.

Conversion rejects an output that aliases the source (including symbolic and hard links) and serializes operations to protect progress and cancellation state. Lottie/TGS subprocesses run asynchronously with continuously drained output. Diagnostic logs record process IDs, arguments, duration, exit status, bounded error-output tails, and 30-second running checkpoints. See [Runtime diagnostics](GUI/Docs/Diagnostics.md) for performance fields and sample-capture guidance. Memory checkpoints include window counts; a background main-queue probe records responsiveness delays and recovery without treating them as confirmed deadlocks.

The top toolbar places a live, in-process resource monitor immediately beside the central Pre-Release badge. Memory and thread histories use independent lightweight samplers and timers, with refresh intervals of 7 and 7.5 seconds on a fresh installation. The compact charts show actual samples from startup, restrained grid lines, current-value markers, and calibrated memory and thread scales. Their source retains attribution to the MIT-licensed [Hop](https://github.com/antonyshakirov/hop) sparkline. Under **Settings → General → Toolbar graphs**, change the sampling interval, typography, and colors for each graph. Both are enabled on a fresh installation. The main switch pauses both samplers and keeps their individual settings. Use **Customize Toolbar** to set or reset the color of an individual icon.

If GIF size reduction fails or is cancelled, the already converted GIF is restored. If a conflicting file prevents restoration, the recovery copy is retained and its exact path is recorded in the diagnostic log.

## Comparison and synchronization

File comparison, directory comparison, and synchronization are large specialist tasks—not small checkboxes in a file manager. MiMiNavigator deliberately delegates them to mature, well-established applications instead of pretending to replace those tools.

Choose your preferred application in **Settings → Diff Tool**. MiMiNavigator can hand selected files or directories to tools such as:

- [KDiff3](https://apps.kde.org/kdiff3/) — recommended free option for files and directories
- [IntelliJ IDEA](https://www.jetbrains.com/help/idea/comparing-files-and-folders.html) — file and directory comparison
- FileMerge / `opendiff` — available with Xcode or Xcode Command Line Tools

The External Tool Doctor detects supported tools and explains what is missing. Synchronization can be connected to the specialized application you already know and trust.

## Screenshots

<table>
  <tr>
    <td><img src="GUI/Docs/dual-panel-workspace.png" alt="MiMiNavigator dual-panel workspace with persistent file lists" width="100%"></td>
  </tr>
  <tr>
    <td align="center"><em>Two-panel file management with persistent tabs, paths, sorting, and file metadata</em></td>
  </tr>
</table>

<table>
  <tr>
    <td><img src="GUI/Docs/advanced-file-search.png" alt="MiMiNavigator advanced Find Files interface and search results" width="100%"></td>
  </tr>
  <tr>
    <td align="center"><em>Advanced Find Files criteria, safe cleanup templates, archive search, and actionable results</em></td>
  </tr>
</table>

<table>
  <tr>
    <td><img src="GUI/Docs/external-tools-diagnostics.png" alt="MiMiNavigator external tools diagnostics settings" width="100%"></td>
  </tr>
  <tr>
    <td align="center"><em>Built-in diagnostics for optional archive, media, search, and conversion tools</em></td>
  </tr>
</table>

<table>
  <tr>
    <td><img src="GUI/Docs/network-neighborhood.png" alt="MiMiNavigator network neighborhood and saved server editor" width="100%"></td>
  </tr>
  <tr>
    <td align="center"><em>Network discovery alongside reusable SFTP, FTP, SMB, and AFP connection profiles</em></td>
  </tr>
</table>

<table>
  <tr>
    <td><img src="GUI/Docs/media-converter.png" alt="MiMiNavigator media metadata, preview, and conversion presets" width="100%"></td>
  </tr>
  <tr>
    <td align="center"><em>Media metadata, inline preview, and video, audio, image, or GIF conversion presets</em></td>
  </tr>
</table>

## Install

The current DMG is signed and notarized by Apple. No App Store account or subscription is required. Homebrew is optional.

1. [Download the latest MiMiNavigator release](https://github.com/senatov/MiMiNavigator/releases/latest) for macOS 27 or newer. For macOS 26, use [v0.9.1.2](https://github.com/senatov/MiMiNavigator/releases/tag/v0.9.1.2).
2. Open the DMG and drag MiMiNavigator to Applications.
3. Launch it from Applications. If the shared Applications folder is read-only for your account, copy the app to `~/Applications` and launch that copy to allow in-app updates.

Full Disk Access is optional. If macOS opens the Privacy & Security overview, select **Full Disk Access** yourself. On German systems, follow **Systemeinstellungen → Datenschutz & Sicherheit → Festplattenvollzugriff**. For individual folders, use **Dateien & Ordner**. You can continue without changing permissions and return via **Settings → Permissions**.

[Browse all releases](https://github.com/senatov/MiMiNavigator/releases)

## Optional command-line tools

On first launch, **Set Up External Tools** lists missing optional programs after the access prompts. Choose **Install** for one feature or **Install All via Homebrew** for the listed formulas. **Continue** skips setup. No install starts without a click. Browsing, ZIP and TAR work with macOS tools. Reopen the list in **Settings → External Tools → Set Up Tools**.

If Homebrew is missing, open the [official installation instructions](https://brew.sh) from setup, finish installation and click **Re-check**. If an install fails, copy the displayed command into Terminal and re-check afterwards. FFmpeg includes ffprobe. RAR and UnRAR have separate download links and require manual installation.

On a shared Mac, ask the Homebrew owner to run `brew install sevenzip unar` from their account for additional archive formats. Then use **Check Tools** in your account. MiMiNavigator skips installation when the account cannot manage the Homebrew directories or lock files.

For video → GIF, **Automatic** tries [Supergif](https://github.com/jordanful/supergif) for clips up to 30 seconds, then gifski and FFmpeg. Batch video → GIF uses Automatic. Supergif buffers decoded frames, so use the clip length field for longer sources. Its high quality, balanced and compact presets use rates 0.5, 1 and 2.5 at 20 fps. If you choose Reduce Size, compression increases before resolution, frame rate and finally duration are reduced. Install via Settings → External Tools or `brew install jordanful/tap/supergif` (requires Python 3.11+, FFmpeg and ffprobe).

Optional tools include Git, ffmpeg (including ffprobe), Supergif, gifski and sshpass. WebP stickers additionally require cwebp (`brew install webp`). Telegram TGS and Lottie JSON rendering uses the bundled TelegramMessenger/rlottie helper.

GUI Git clients (Fork, GitHub Desktop, Sourcetree, Tower, and Sublime Merge) and comparison apps are chosen separately in Settings; they are not installed automatically. For later tool checks or repair, use **Settings → External Tools**. Developers can refresh the recommended tool set with:

```zsh
zsh Scripts/update_external_tools.zsh
```

More detail is available in the focused documentation:

- [Photo EXIF dates, GPS, Finder Comments, and batch image conversion](GUI/Docs/Photo_Metadata.md)

- [Diff tools setup](GUI/Docs/DiffTools_Setup.md)
- [Supported archive formats](GUI/Docs/Supported_Archive_Formats.md)
- [Cloud Share+Link](GUI/Docs/Cloud_Share_Link.md)
- [Archive virtual filesystem](GUI/Docs/Archive_VirtualFS_ParentNav.md)

## Cloud storage

Cloud drives mounted under `~/Library/CloudStorage` appear automatically. This includes iCloud Drive and desktop clients for Google Drive, Dropbox, OneDrive, Proton Drive, and other providers that expose a normal filesystem location. `rclone` mounts are available through `/Volumes`.

MiMiNavigator remains a filesystem browser. Its narrow Google Drive and Dropbox integrations publish selected items and create sharing links; the providers' own applications remain responsible for storage and synchronization.

## Keyboard workflow

MiMiNavigator uses a **Total Commander/Norton Commander** shortcut layout by default. Globally reserved macOS combinations remain unassigned, and attempts to record them show a warning without changing the current shortcut. Function keys are displayed as `F2`, `F4`, and so on even when the physical keyboard requires `Fn`. See [Keyboard shortcuts](GUI/Docs/Keyboard_Shortcuts.md).

### Local file actions

Right-click a local file to use the quick action row. Choose **Add to Shelf** in several directories to collect a batch for copying or moving. **Programs Using This File…** opens a separate sheet with a refresh action.

## Build from source

For [v0.9.3.3](https://github.com/senatov/MiMiNavigator/releases/tag/v0.9.3.3), check out the matching tag before opening Xcode. The eleven public binary packages use MiMiKits revision `24ceab1`.

MiMiNavigator downloads the compiled MiMiKits libraries through Swift Package
Manager. Contributors do not need access to their private implementation sources.
See [Binary package distribution](GUI/Docs/Binary_Packages.md) for the supported
platform and maintainer workflow.

The notarized release script uses a fresh temporary build and DMG staging directory for each run. It preserves open Xcode sessions, existing DerivedData, and shared SwiftPM caches. If a cached package is missing a pinned Git object, the resolver quarantines only that package checkout and downloads it again. Build artifacts remain available at the paths printed in the release log for verification and later cleanup.

Requirements:

- macOS 27+ on Apple Silicon (for current source builds)
- Xcode 27 with Swift 6.4
- CMake from Homebrew (`brew install cmake`) to compile the bundled rlottie renderer

```zsh
git clone https://github.com/senatov/MiMiNavigator.git
cd MiMiNavigator
zsh Scripts/stamp_version.zsh
open MiMiNavigator.xcodeproj
```

Press `⌘R` in Xcode, or build from the command line:

```zsh
zsh Scripts/stamp_version.zsh
xcodebuild -scheme MiMiNavigator -configuration Debug \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

Advanced Find Files includes Large stale files, App leftovers, Empty old folders, Old downloads (older than six months), and Recently modified (last seven days) templates. Criteria checkboxes under the templates enable or disable item type, recursion, system exclusions, deletability, size, age, modification date, and template-specific filters. Compact dropdowns offer ages of 1, 3, or 6 months and 1 or 2 years, and minimum sizes of 50, 100, 250, or 500 MB and 1 GB (inclusive). Choosing a size clears the upper limit; custom criteria are available on the Manual tab. Search in is a shared directory-only field above Search and Advanced. The folder picker excludes files, typed file paths are rejected, and a selected file no longer replaces the panel directory. Search tabs share the main panel tab surface, and search actions and selected templates use the common toolbar button style. Advanced search has Templates and Manual subtabs, each showing only its own controls; switching retains each editor’s values for the current window. Use Autofit to fit the result columns to their contents. The results table uses the system row and selection appearance. Selected truncated names and locations expose the same glass indicator as the main panels to reveal the full text. Results start in a compact bottom pane with a draggable divider. Results Window opens the same live results and selection in an independent resizable window; closing the search window also closes this results window and clears the in-memory results. Selecting a template again restores its defaults. Results are candidates for review, not automatic deletion recommendations.

### Cleanup: automatic review and on-device AI

Cleanup starts automatically with MiMiNavigator. One background task scans eligible roots in sequence, then waits six hours after a full pass before revisiting them. It does not need an on/off switch. Work pauses while the app is in the foreground, system load is high, or thermal conditions are unsuitable.

The scan covers the user's home directory and writable local volumes. It does **not** scan every part of macOS: system, cloud, Time Machine, and development locations are excluded, as are locations the app cannot read. SQLite records completed directory checkpoints and candidate snapshots. After an interruption or restart, directory traversal resumes from the last committed directory; interrupted hashing may run again, but saved content hashes can be reused.

Results accumulate in the Cleanup tab as scanning progresses and persist between sessions. Deterministic checks find exact file and leaf-folder duplicates, old installers, temporary files, old empty folders, and stale PID files. The table follows the Find Files results layout and sorts by name, location, modification date, size, and kind. Location paths open the containing directory in the active panel; clicking an empty or duplicate folder's name opens that folder. Paths use readable body-sized, high-contrast link text.

For possible leftovers from uninstalled applications, Cleanup can also use Apple's **on-device Apple Intelligence Foundation Models** API. This optional review receives the candidate's path and category, not its file contents, and returns a conservative `KEEP` or `REVIEW` suggestion. It runs only when the system model is available and ready; all deterministic checks still work without it. AI suggestions are not proof that an item is safe to delete.

Cleanup never deletes automatically. The user selects individual candidates or duplicate-group copies, confirms the action, and the app rechecks the candidate and retains at least one verified copy before moving selected items to Trash.

For a shorter user-facing explanation, see the [Cleanup guide](https://miminavi.tech/cleanup).

## Architecture

MiMiNavigator is a native SwiftUI application using Swift 6.4 strict concurrency. The code is organized around a small set of product areas:

```text
GUI/Sources/
├── App and state
├── Panels, tabs, navigation, and selection
├── File operations and context menus
├── Find Files and Multi-Rename
├── Archives and media tools
├── Remote servers, network, and cloud sharing
├── Settings, hotkeys, and external tools
└── Diagnostics and persistence

Packages/
├── ArchiveKit and CacheKit
├── FavoritesKit and RenameKit
├── FileModelKit and ScannerKit
└── LogKit and NetworkKit
```

Actors isolate scanning, archive sessions, search, and persistent cache work. Observable main-actor state drives the interface. Reusable implementation lives in FileModelKit, ScannerKit, ArchiveKit, FindFilesKit, NetworkKit, MediaMetadataKit, ExternalToolsKit, CacheKit, FavoritesKit, RenameKit, and LogKit. GRDB/SQLite provides a bounded persistent cache for directory sizes and validated file hashes.

For implementation details, start with [CONTRIBUTING.md](CONTRIBUTING.md), the documents in [GUI/Docs](GUI/Docs), and the source-level `AGENTS.md` guidelines.

## Roadmap

Planned work includes saved workspaces, a command bar, further Finder integration, and CloudKit synchronization for non-secret settings.

The [staged improvement plan](GUI/Docs/Staged_Improvement_Plan.md#network-and-remote-storage-backlog) tracks the remaining remote-storage work in order: NFS mounts, FTPS, SMB diagnostics, and Backblaze B2 compatibility. It also tracks live-server verification for WebDAV and S3.

Comparison and synchronization remain integrations with dedicated external tools configured through Settings.

## Contributing

Contributions are welcome. Fork the repository, read [CONTRIBUTING.md](CONTRIBUTING.md), build locally, and open a pull request with a clear description and screenshots for interface changes.

Useful contribution areas include tests, localization, performance, previews, themes, remote backends, and improvements to existing workflows. The full release history lives in [CHANGELOG.md](CHANGELOG.md), so this README stays focused on what the application is and how to use it.

## Credits

MiMiNavigator builds on excellent open-source work, including SwiftyBeaver, GRDB.swift, Citadel, SwiftNIO, Swift Crypto, BigInt, TelegramMessenger/rlottie, FFmpeg, gifski, 7-Zip, and unar. The complete version, source, and license inventory is maintained in [Third-Party Notices](THIRD_PARTY_NOTICES.md).

MiMiNavigator is developed by **Iakov Senatov** — Diplom-Ingenieur (Chemical Process Engineering), with 35 years of programming experience.

## LibreNMS monitoring

In **Settings → Network**, enter the HTTPS address of an existing [LibreNMS](https://www.librenms.org/) installation and an API token created for a user with access to the relevant devices. Select **Test & Save** to verify the API connection and store the address and token in macOS Keychain. **Disconnect** removes the saved connection.

Open a device’s info in **Network Neighborhood** to see its LibreNMS status, last poll time when available, and a link to the device page. MiMiNavigator matches by IP address or exact hostname. The status reflects the LibreNMS server’s latest observations. **Connect to Server** provides diagnostics for the Mac’s own connection attempts.

MiMiNavigator uses an independently implemented Swift client for the [LibreNMS API](https://docs.librenms.org/API/). The separately installed LibreNMS server is licensed under [GPL-3.0-or-later](https://github.com/librenms/librenms/blob/master/LICENSE.txt).

## License

[AGPL-3.0](LICENSE) with an [additional permission for MiMiKits](AGPL_ADDITIONAL_PERMISSION.md) — Iakov Senatov

<p align="center">
  <a href="https://www.linkedin.com/in/iakov-senatov-07060765"><img src="https://img.shields.io/badge/LinkedIn-Iakov_Senatov-0077B5?logo=linkedin&logoColor=white" alt="LinkedIn"></a>
  <a href="https://github.com/senatov"><img src="https://img.shields.io/badge/GitHub-senatov-181717?logo=github&logoColor=white" alt="GitHub"></a>
</p>
