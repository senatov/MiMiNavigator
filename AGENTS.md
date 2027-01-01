# MiMiNavigator — Codex AI Guidelines

## Project Overview
MiMiNavigator is a dual-panel file manager for macOS, built with Swift 6.4 and SwiftUI. Inspired by Total Commander and Norton Commander.

## ⚠️ CRITICAL RULES — NEVER VIOLATE
1. **Commit completed repository changes unless the user explicitly says not to; never push without an explicit request**
2. **NEVER add AI signatures in code** — No AI attribution comments or markers
3. **Always run `Scripts/git_cleanup.zsh`** before any git commit
4. **Use zsh only** — Never bash or default shell for MiMiNavigator work
5. **Commit `Packages/` changes separately** (cd into Packages dir first, each kit is an independent Swift package)
6. **Git commit messages**: short English, lowercase, no slangy

## 🎯 Development Guidelines

### Code Quality
- During work, regularly report concrete defects, shortcomings, ambiguities, and suspected regressions encountered. Distinguish confirmed findings from hypotheses.
- **No file over 400 lines** — extract to new files
- **English comments only** — no Russian/German in code
- **`#colorLiteral` for colors** — never hardcoded RGB strings
- **Logging tags**: `[Component]` format (e.g. `[Rename]`, `[Scan]`, `[FileOps]`, `[Selection]`)
- **`// MARK: - Name`** directly above every class/struct/enum/non-trivial method
- **No blank lines inside method bodies**
- **`nonisolated(unsafe)`** for Swift 6 NSCache statics; for popup event monitors use `PopupEventMonitors` class (three `Any?` fields only)

### Swift and SwiftUI Review
- Before changing SwiftUI code, trace the affected state owner, data dependencies, view identity, and event path. Review the surrounding declarations, not only the edited lines.
- For new or substantially changed view sections with their own data dependencies, prefer a dedicated `View` type receiving only the values it needs over a computed `some View` property or helper method. Do not rewrite unrelated existing helpers merely to satisfy this preference.
- In `List` and lazy stacks, keep `ForEach` identity stable and produce a predictable number of rows per element. When membership is conditional, prepare the filtered collection before `ForEach`; avoid repeatedly filtering a large collection in `body`.
- If SwiftFairy is connected and available, consult its relevant guidance for meaningful Swift/SwiftUI changes and audit the affected code afterward. Check each finding against the surrounding code before applying it. Do not block work or install/activate SwiftFairy just to satisfy this review step.
- For changed UI interactions, verify the running Debug app, including visible hit areas and accessibility actions where relevant. A static review and a successful build do not establish interaction correctness.

### Programmatic Scrolling
- Identify whether the target is a SwiftUI `ScrollView`, `List`, or an AppKit `NSScrollView` before choosing an API. Use `ScrollViewReader` for `List`; consider `ScrollPosition` for new `ScrollView` interactions that need a bound item, edge, or offset. Do not replace an existing reader without preserving its scrolling behavior.
- Use `defaultScrollAnchor` for initial placement, not for later jumps. For ID-based `ScrollPosition` scrolling, give targets stable explicit IDs and configure the intended anchor. To read the visible ID during user scrolling, establish the ID type and use `viewID`; `edge`, `point`, `x`, and `y` do not track manual movement.
- Use `onScrollGeometryChange` when continuous user-driven offset or geometry is actually needed. Project only the small `Equatable` value the feature uses, so scrolling does not trigger unnecessary view updates.
- Preserve the file panel's Finder-style minimum scrolling, pinned header, and native scroll-view setup when changing its navigation. Verify trackpad scrolling, keyboard selection and jumps, resize, and jump buttons in the running app.

### Build & Run
- **Builds only on user's Mac** using zsh, never on remote
- `⌘R` in Xcode or `Scripts/build_debug.zsh`
- **Before a manual Xcode build**: run `zsh Scripts/stamp_version.zsh` to sync version from git tag; `Scripts/build_debug.zsh` already performs this step

### Testing
- Unit tests: test targets alongside packages in `Packages/`
- UI interactions: verify in running Debug app (hit areas, accessibility)
- Release builds: `Scripts/test_release_build.zsh`, `Scripts/verify_release_bundle.zsh`

### Localization
- Strings live in `GUI/Sources/Localization/L10n.swift` using `String(localized:)` with comments
- Feature-specific strings may have their own L10n file (e.g. `FindFiles/FindFilesL10n.swift`)
- Always provide `comment:` parameter for `String(localized:)`

### Version Management
- `Scripts/refreshVersionFile.zsh` — main script: writes `curr_version.asc` + updates `MARKETING_VERSION` in pbxproj from git tag
- `Scripts/stamp_version.zsh` — thin wrapper calling `refreshVersionFile.zsh`
- Version in window title reads from `CFBundleShortVersionString` (plist)
- DEV BUILD badge reads from `curr_version.asc` (date + host)

### Architecture Patterns
| Pattern | Usage |
|---------|-------|
| `@Observable` + `@MainActor` | `AppState`, `MultiSelectionManager`, `TabManager` |
| `@MainActor` + `@Observable` | `CntMenuCoord` — singleton, all context menu actions |
| `actor` | `DualDirectoryScanner`, `ArchiveManager`, `FindFilesEngine` |
| `AsyncStream` | `FindFilesEngine` streaming results |
| `AutoFitScheduler` | Singleton for sequential column autofit (L→R), no per-view race |
| `ExternalToolRegistry` | Registry of CLI tools (7z, ffmpeg) with install status + Settings pane |
| `CloudLinkShortener` | Shared Google Drive/Dropbox shortener using `mimiNavi` + 8 random Base62 characters |
| Swift Package (dynamic) | `FavoritesKit`, `LogKit`, `NetworkKit` |

### Packages workflow
- Each kit under `Packages/` is an independent Swift package (ArchiveKit, CacheKit, ExternalToolsKit, FavoritesKit, FileModelKit, FindFilesKit, LogKit, MediaMetadataKit, NetworkKit, RenameKit, ScannerKit)
- Put reusable domain and service fixes in the owning package; do not duplicate them in the application
- **Kit changes re-sync and publish automatically**: a post-commit hook in `Packages/.git/hooks/post-commit` (install once per clone: `zsh Scripts/install_kit_sync_hook.zsh`) runs `Scripts/sync_public_kits.zsh` after every commit in `Packages/`. It rebuilds stale artifacts, publishes the `kits-<id>` GitHub release, updates the committed `BinaryPackages/` wrappers and pins, then restores the local source-mode override. Log: `build/kits-sync.log`; a macOS notification reports success/failure. Manual run: `zsh Scripts/sync_public_kits.zsh`. Do not commit in `Packages` while a sync is running (lock file `build/kits-sync.lock`; a conflicting sync aborts loudly). This hook is the sanctioned exception to the no-auto-push rule below — it was requested explicitly.
- Dev builds use source mode (`zsh Scripts/use_source_packages.zsh`); the override is protected with `git update-index --skip-worktree` on `project.pbxproj` and `Package.resolved` (done by the installer) so git operations never resurrect the stale binary mode. The committed pbxproj stays in public binary mode on purpose: public clones must build without the private `Packages/` repo; release gates (`Scripts/BinaryPackages/check_release.py`) enforce this.
- Keep `Packages/` and the main repository changes separate for review and commit them separately

### Firmlink Handling
macOS firmlinks (`/tmp` ↔ `/private/tmp`, `/var` ↔ `/private/var`, `/etc` ↔ `/private/etc`) cause:
- `URL.resourceValues(forKeys: [.isDirectoryKey])` returning `isDirectory == false` for `/tmp`
- `CustomFile.urlValue` storing `/private/tmp/X` while file is at `/tmp/X`
- Always use `FileManager.fileExists(atPath:isDirectory:)` as fallback for directory checks
- Use `resolveSourceURL()` pattern for file operations on firmlink paths

### Xcode Project
- Xcode 16+ filesystem-based structure — files in folders appear in build automatically
- Never edit `project.pbxproj` to add/remove source files
- Do edit it automatically when adding/removing packages or targets

### DMG Release
- `Scripts/notarize_release.zsh <version>` — full pipeline: build → sign → DMG → notarize → staple → GitHub
- DMG has background image + `/Applications` symlink (drag-to-install UX)
- `Scripts/generate_dmg_background.zsh` — generates Retina background (requires Pillow)
- Environment variables: `MIMI_TEAM_ID`, `MIMI_SIGN_IDENTITY`, `MIMI_KEYCHAIN_PROFILE`
- `MIMI_RELEASE_LOCAL_ONLY=1` — stop after notarization, skip GitHub publishing
- Release script pushes git refs automatically — this is its designed behavior (exception to the general no-auto-push rule)
- Version files (`curr_version.asc`, `release_date.asc`, `project.pbxproj`) are auto-restored on failure

### Context Menu Architecture
- `⌥ R-Menu` (Option+right-click) shows alternative operations (File Ops vs. File Type)
- "File Ops" submenu groups cut/copy/paste/duplicate
- Background panel menu: paste, new folder, new file, copy path, add to favorites
- DMG/PKG/ISO/JAR: double-click opens with system; extract only via R-Menu

### Cloud Share+Link
- Google Drive and Dropbox use the shared `CloudLinkShortener`
- Short aliases: `mimiNavi` + 8 random Base62 characters (spoo.me max 16 total)
- Dropbox OAuth uses PKCE and Keychain refresh-token storage
- Full design notes: `GUI/Docs/Cloud_Share_Link.md`

### Git Workflow
- Never git push automatically during development — only commit
- Exception: `Scripts/notarize_release.zsh` pushes refs as part of the release pipeline (by design)
- Iakov pushes manually himself during development
- Commit message style: short English, e.g. `"fix rename: firmlink resolve, panel tracking"`
- After every completed fix, include a detailed proposed commit message of 250-450 characters explaining the problem and what was changed.

## 📁 Key Directories

```
GUI/Sources/
├── App/                # Entry point, AppBuildInfo, AppToolbarContent, diagnostics
├── States/AppState/    # Global state, selection, navigation, refresh, lifecycle
├── Features/
│   ├── Panels/         # File panels, table, rows, ZebraBackgroundFill
│   ├── Tabs/           # Tab system
│   ├── Network/        # SMB/AFP discovery, Network Neighborhood
│   ├── ConnectToServer/# SFTP/FTP connectivity
│   ├── ConvertMedia/   # Convert Media dialog, service, ffmpeg/ImageIO/Lottie
│   ├── TransferRemote/ # Remote connection manager
│   ├── Preview/        # Workspace preview pane
│   ├── Progress/       # Progress panel
│   ├── MultiRename/    # Batch rename
│   ├── GitStatus/      # Git integration
│   ├── GitHubStar/     # GitHub star prompt
│   ├── FinderSidebar/  # Finder sidebar integration
│   ├── Notifications/  # Notification center
│   └── Popups/         # Popup windows
├── ContextMenu/
│   ├── ActionsEnums/   # FileAction, DirectoryAction, etc.
│   ├── Dialogs/        # RenameDialog, HIGAlertDialog, PackDialog, FileConflictDialog, etc.
│   ├── Menus/          # Context menus
│   └── Services/
│       ├── Coordinator/    # FileActionsHandler, DirectoryActionsHandler, ActiveDialog
│       ├── FileOperations/ # FileOperationsService + extensions (Delete, Rename, SymLink)
│       ├── DropboxShare/   # Dropbox OAuth PKCE, mounted paths, API sharing
│       └── GoogleDriveShare/# Google OAuth, upload API, shared CloudLinkShortener
├── Services/
│   ├── Archive/        # VFS, extract, repack
│   ├── Scanner/        # DualDirectoryScanner, FSEventsDirectoryWatcher
│   └── DiffTool/       # Diff tool launcher, registry
├── FindFiles/          # Search UI, engine, junk scan, L10n
├── ExternalTools/      # ExternalToolRegistry, install popover, doctor, Settings pane
├── MediaInfo/          # Media info panel, preview, conversion
├── BreadCrumbNav/      # PathAutoCompleteField (NSPanel popup, click-outside dismiss)
├── HotKeys/            # Keyboard shortcuts
├── Settings/           # Preferences UI (all panes)
├── Localization/       # L10n strings
├── Config/             # ColorTheme, StringAppleScript
├── SplitLine/          # Custom split view
├── Menus/              # Volumes dropdown
├── AppDelegates/       # AppDelegate
└── Update/             # Update checker, installer, GitHub release

Packages/               # Independent Swift packages (each has own Package.swift)
├── ArchiveKit/         # Archive VFS, extract, repack
├── CacheKit/           # Persistent cache store
├── ExternalToolsKit/   # External tool catalog
├── FavoritesKit/       # Favorites store, bookmarks, scanner
├── FileModelKit/       # CustomFile model, media conversion presets
├── FindFilesKit/       # Search engine, archive searcher, native zip reader
├── LogKit/             # Logging (SwiftyBeaver wrapper)
├── MediaMetadataKit/   # Media info report builder
├── NetworkKit/         # Network discovery, share enumerator, device fingerprinter
├── RenameKit/          # Rename operations
└── ScannerKit/         # File scanner
```

## 🔧 Common Tasks

### Add new file to project
1. Create the file in the appropriate directory; Xcode's filesystem-based structure includes it automatically.
2. Edit `project.pbxproj` only when adding or removing a package or target.

### Run before commit
```zsh
cd /Users/senat/Develop/MiMiNavigator
zsh Scripts/git_cleanup.zsh
```

### Update version before build
```zsh
zsh Scripts/stamp_version.zsh
```

### Log locations
- Console: SwiftyBeaver to stdout
- Sandboxed: `~/Library/Containers/Senatov.MiMiNavigator/Data/Library/Application Support/MiMiNavigator/Logs/MiMiNavigator.log`
- External: `/private/tmp/MiMiNavigator.log`

## ⚠️ Common Mistakes to Avoid

- **Over-Engineering**: Adding "defensive" code not requested. Three similar lines > premature abstraction
- **Guessing Before Reading**: Always read the file before suggesting changes
- **Scanner race conditions**: Always call `scanner.clearCooldown(for:)` before explicit `refreshFiles` after file operations
- **Panel detection**: When both panels show same directory, `panelForPath` is ambiguous — pass `panel: PanelSide` explicitly
- **Force unwrapping**: Avoid `URL(string:)!`, use optional binding instead

## Dependencies

- **SwiftyBeaver** — logging (via LogKit)
- **Citadel** — SSH/SFTP (local Swift package; see [upstream provenance](Vendor/Citadel/UPSTREAM.md))
- **rlottie** — Lottie animations (Vendor/rlottie)
- **TelegramRlottieRenderer** — Telegram-sticker-style Lottie rendering (Vendor/TelegramRlottieRenderer)
- **p7zip** — external CLI tool for archive formats (`brew install p7zip`), managed via ExternalToolRegistry
