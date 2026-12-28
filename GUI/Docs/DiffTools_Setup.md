# Diff Tools Setup.

MiMiNavigator uses external diff tools depending on what is being compared.

## Tool Discovery and Active Tool

Built-in application presets are resolved dynamically. MiMiNavigator checks the
configured path and the standard macOS application domains, including:

- `/Applications`
- `~/Applications`
- `/Network/Applications`
- `/System/Applications`
- the corresponding `Utilities` directories

Settings shows the resolved application or executable path. The Zed presets
launch the CLI inside the resolved application bundle.
Availability is refreshed when the Diff Tools pane opens and whenever
MiMiNavigator becomes active, so an application installed while Settings is open
does not require a restart.

`Active Tool` persists the explicit selection. Selecting an installed tool also
enables it. `Auto (best available)` remains available when automatic priority
selection is preferred. Uninstalled tools remain visible in the tools list but
are omitted from the Active Tool picker.

## Files and Directories → Beyond Compare

Beyond Compare may be installed for all users in `/Applications` or only for the
current user in `~/Applications`. Both locations are detected automatically.
MiMiNavigator launches the executable from the resolved application bundle and
supports both file and directory comparison.


## Files → FileMerge (opendiff)

Bundled with Xcode. No installation needed if Xcode is installed.

```
xcode-select --install
```

## Files and Directories → KDiff3

Free comparison tool from KDE. Install via Homebrew:

```zsh
brew install --cask kdiff3
```

Homebrew installs the application as `/Applications/kdiff3.app` and creates the
`kdiff3` command-line launcher. MiMiNavigator passes both selected paths directly
to KDiff3 and supports file and directory comparison.

### Window Positioning

KDiff3 window is positioned **dynamically over the MiMiNavigator main window**
via AppleScript after launch. Window coordinates from the config file are ignored.

## Files and Directories → Zed and Zed Preview

Open **Settings → Diff Tool**. Use **Install…** next to either channel to install it through Homebrew, then select that channel under **Active tool**. You can also install from [Zed Downloads](https://zed.dev/download) or from Terminal.

```zsh
brew install --cask zed
brew install --cask zed@preview
```

The presets launch the bundled CLI with `--diff` to compare files or recursively compare directories. Zed displays directory differences in a single Multi Diff view. The Compare action requires a Zed build with `--diff` support.

See the [Zed CLI reference](https://zed.dev/docs/reference/cli).

## Homebrew Tool Refresh

Run the project maintenance script to remove DiffMerge/RAR, install KDiff3,
`unar` and `sevenzip`, refresh packages, and relink configured formulas:

```zsh
zsh Scripts/update_external_tools.zsh
```
