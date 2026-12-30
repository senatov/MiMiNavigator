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

MiMiNavigator is a free, open-source, native two-panel file manager for macOS, inspired by Total Commander and Norton Commander. It keeps sources and destinations visible, remembers tabs and views, and handles everyday file work without a pile of Finder windows.

**Current releases require macOS 27 or later on Apple silicon.** The final macOS 26-compatible release is [v0.9.1.2](https://github.com/senatov/MiMiNavigator/releases/tag/v0.9.1.2). See [Install](#install) for the upgrade path.

## What it does

### Two-panel file work

- Browse two locations side by side in List, Thumbnail, Tree or Preview mode. Tabs, history, paths and preferences persist between sessions. Copy, move, rename and inspect with the keyboard or mouse.
- Right-click a selected group to act on it, or a different item to act on that item. **Add to Shelf** collects files across directories for a later copy or move. Get Info is a single-item action; group attributes and Finder tags are available separately.
- Drag files onto a highlighted folder or the Parent button, then choose Copy or Move. Preview follows the active selection and can swap sides. Text preview includes live search, highlighting, result navigation and remembered per-extension display modes.
- File icons prefer document artwork registered by macOS and installed applications. Common archives have recognizable format artwork and color-coded labels; rare unregistered formats fall back to their extension. DMG and encrypted-archive artwork remain distinct. List, thumbnails, search, preview and drag images share icon resolution.
- **Open With → View as Text / View as Hex** opens read-only inspection. Configure favorite external apps, per-mode arguments and temporary copies under **Settings → Preview → Open With editors**. Changes to a temporary copy do not affect its source.
- Show optional columns for Finder metadata such as tags, comments, owner, permissions and last-opened date; remote entries show only metadata available from their server.

### Find and clean safely

Find files by name, content, size or date, including inside supported archives. Advanced presets cover large or stale files, application leftovers, old downloads, empty folders and recently modified files. Search results can open the containing directory, be sorted, or appear in an independent results window.

Cleanup scans eligible home and writable local-volume locations in the background. System, cloud, Time Machine and development locations are excluded. Results persist locally and can be reviewed during an ongoing scan. Optional on-device Apple Intelligence reviews possible application leftovers by path and category; it does not read candidate file contents and is not proof of safe deletion.

**Nothing is deleted automatically.** Cleanup rechecks selected candidates, retains at least one verified duplicate copy and uses Trash. Local file operations use macOS Trash; File Provider locations such as OneDrive use Finder-compatible recycling. Protocol-based remote servers may lack a recoverable deletion facility.

See [Cleanup guide](https://miminavi.tech/cleanup) and [cleanup architecture](GUI/Docs/AI_Cleanup.md).

### Batch rename and archives

Rename groups with masks, counters, replacements, case conversion and live conflict checks. F2 and Multi-Rename remove unintended spaces around dots before checking names.

Browse supported archives as virtual folders, including nested archives. Copy items out, or modify and save on exit when repacking is supported. **Create Archive** groups available formats in one context-menu submenu; the last confirmed format and default appear first. Originals stay intact unless you opt to remove them. Passwords and compression levels are available where the format supports them.

ZIP and TAR use macOS tools. Other formats may need 7-Zip, unar or compression filters. RAR creation needs RARLAB's independently installed `rar`; extraction can use UnRAR, unar or 7-Zip. RAR creation is optional and its executable is not bundled. See [supported archive formats](GUI/Docs/Supported_Archive_Formats.md) and [archive sessions](GUI/Docs/Archive_VirtualFS_ParentNav.md).

### Remote, cloud and media

- Discover network devices and SMB/AFP shares. Browse SFTP, FTP, WebDAV and S3-compatible storage through connection profiles. Browse, copy and edit according to each backend's permissions; S3 currently supports browsing and copying with access-key authentication (up to 5 GB per upload).
- Cloud drives mounted by provider applications under `~/Library/CloudStorage` or `/Volumes` appear as filesystem locations. Google Drive and Dropbox additionally offer selected-item publishing and share links; synchronization remains the provider's responsibility. See [Cloud Share+Link](GUI/Docs/Cloud_Share_Link.md).
- Network device details can export JSON or import an existing Nmap XML inventory without starting a scan. An existing LibreNMS installation can be connected in **Settings → Network** with its HTTPS URL and API token to display the latest observed device status. The token stays in macOS Keychain.
- Inspect image and media metadata, EXIF capture dates and GPS, and apply photo metadata to supported files. Convert image, audio and video batches. Automatic video-to-GIF uses Supergif for short clips, then gifski and FFmpeg; the size-reduction workflow preserves the previous result on failure. See [photo metadata](GUI/Docs/Photo_Metadata.md) and [Telegram media formats](GUI/Docs/Telegram_Media_Formats.md).

### Keyboard and diagnostics

The default keyboard layout follows Total Commander/Norton Commander. Reserved macOS shortcuts cannot be assigned; refer to [keyboard shortcuts](GUI/Docs/Keyboard_Shortcuts.md).

If a folder total looks too small, check the [directory size log entries](GUI/Docs/Diagnostics.md#incomplete-folder-sizes) for unreadable subfolders. Optional memory and thread graphs in **Settings → General → Toolbar graphs** show in-process resource usage. The Pre-Release badge opens recent operation notices. Diagnostics and error reporting are described in [Runtime diagnostics](GUI/Docs/Diagnostics.md); error reports can be reviewed before the user publishes them.

## Comparison and synchronization

Select an external tool in **Settings → Diff Tool**. MiMiNavigator sends files and directories to mature comparison applications rather than implementing a separate synchronization engine.

- [KDiff3](https://apps.kde.org/kdiff3/) for file and directory comparison.
- [Zed and Zed Preview](https://zed.dev/) for files and recursive directory comparisons. Install either channel from **Settings → Diff Tool**.
- FileMerge / `opendiff` with Xcode Command Line Tools.

See [Diff tools setup](GUI/Docs/DiffTools_Setup.md).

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

1. Download the [latest signed and notarized Mac DMG](https://github.com/senatov/MiMiNavigator/releases/latest).
2. Open it and drag MiMiNavigator to Applications. If that shared folder is read-only, use `~/Applications`.
3. Launch the application. Full Disk Access is optional; grant only the access you need in **System Settings → Privacy & Security** or reopen **Settings → Permissions**.

No App Store account, subscription or Homebrew installation is required for basic use. Users upgrading from **v0.9.1.2** on macOS 27 must install the first newer version manually because that older updater does not report the host OS. The current updater verifies compatibility before replacing the app.

## Optional command-line tools

On first launch, **Set Up External Tools** lists optional programs. Install individually, use **Install All via Homebrew** for supported formulas, or choose **Continue** to skip. Later, open **Settings → External Tools → Set Up Tools** and select **Re-check** after installing a tool.

- Archive formats: `sevenzip`, `unar`, `lz4`, `zstd`, `lzop`. Basic ZIP and TAR work with macOS tools.
- RAR: download the official macOS package from [RARLAB](https://www.rarlab.com/download.htm), place its executable in `~/.local/bin` or `/usr/local/bin`, and re-check. RAR is not bundled and is subject to its own license.
- Media: FFmpeg (includes ffprobe), [Supergif](https://github.com/jordanful/supergif) and gifski. Choose **Set Up Supergif…** in **Convert Media** for a video-to-GIF preset, or install it under **Settings → External Tools**. Supergif handles clips up to 30 seconds and uses FFmpeg and ffprobe. For manual installation, run `brew install jordanful/tap/supergif ffmpeg`. WebP sticker conversion uses cwebp; TGS/Lottie rendering uses the bundled rlottie helper. Git and sshpass are optional.
- On a shared Mac, ask the Homebrew owner to install missing formulas from their account. MiMiNavigator does not try to take over Homebrew ownership or require their password.

If Homebrew is absent, use its [official instructions](https://brew.sh). GUI Git clients and comparison apps are configured independently in Settings.

## Build from source

Use the tag corresponding to the release you want to build. SwiftPM uses the public, checksum-pinned MiMiKits packages; a contributor does not need the private source repository. The intended source and generated public pins are recorded in `Scripts/BinaryPackages/MiMiKits.revision` and `BinaryPackages/MiMiKits.revision`.

Requirements: macOS 27+ (Apple silicon), Xcode 27 with Swift 6.4 and CMake for the bundled rlottie renderer.

```zsh
git clone https://github.com/senatov/MiMiNavigator.git
cd MiMiNavigator
zsh Scripts/build_debug.zsh
```

Open `MiMiNavigator.xcodeproj` and run the MiMiNavigator scheme for interactive development. Before a manual Xcode build, run `zsh Scripts/stamp_version.zsh`.

[Contributing](CONTRIBUTING.md) covers tests, formatting and project setup. [Binary package distribution](GUI/Docs/Binary_Packages.md) describes the maintainer's release workflow; [GUI/Docs](GUI/Docs) contains detailed product and implementation guides.

## Architecture and project history

SwiftUI and AppKit present observable main-actor state. Actors isolate directory scanning, archive sessions, search and persistence. The reusable MiMiKits packages cover archive operations, scanning, file models, network, metadata, caching, search, external tools, favorites, rename and logging. GRDB/SQLite provides bounded persistent caches.

- [Changelog](CHANGELOG.md): historical changes by version.
- [Release notes](RELEASE_NOTES.md): downloadable build highlights.
- [Improvement plan](GUI/Docs/Staged_Improvement_Plan.md): technical backlog and historical verification notes.
- [Third-party notices](THIRD_PARTY_NOTICES.md): dependencies, attribution and licenses, including the MIT-licensed Hop sparkline used in toolbar graphs.

Developed by Iakov Senatov.

## License

[AGPL-3.0](LICENSE) with an [additional permission for MiMiKits](AGPL_ADDITIONAL_PERMISSION.md) — Iakov Senatov

<p align="center">
  <a href="https://www.linkedin.com/in/iakov-senatov-07060765"><img src="https://img.shields.io/badge/LinkedIn-Iakov_Senatov-0077B5?logo=linkedin&logoColor=white" alt="LinkedIn"></a>
  <a href="https://github.com/senatov"><img src="https://img.shields.io/badge/GitHub-senatov-181717?logo=github&logoColor=white" alt="GitHub"></a>
</p>
