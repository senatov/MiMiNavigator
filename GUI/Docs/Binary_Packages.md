# Binary MiMiKits distribution

## Status

MiMiNavigator [v0.9.3.3](https://github.com/senatov/MiMiNavigator/tree/v0.9.3.3) uses eleven static Apple silicon XCFrameworks built with
Swift 6.4.4 from MiMiKits revision `24ceab17f9521dde19c188530bf797ef3d380f63`.
The [binary release](https://github.com/senatov/MiMiNavigator/releases/tag/kits-2b95bcf6e1432039)
includes the archives, build metadata and redistribution license. On December 16,
2026, all eleven archives downloaded anonymously and matched the SHA-256 checksums
in the public SwiftPM manifests. The release resolver also completed in a fresh
checkout without the private sources. Both revision files pointed to that commit in v0.9.3.3.

Current builds require macOS 27 or later and Xcode 27 with Swift 6.4.
[v0.9.1.2](https://github.com/senatov/MiMiNavigator/releases/tag/v0.9.1.2)
remains the last macOS 26 release. Its wrappers use `kits-3f53511a20cf81ff`
from MiMiKits revision `d43e581`.

The first artifact set targeted Apple Silicon (arm64), macOS 26 or newer for both
the libraries and the application. It was built with Xcode 27 beta
(27A5252f), Swift 6.4. Earlier Xcode versions are not verified. Build future public
artifacts with the oldest supported compiler and test that compiler explicitly.
SwiftyBeaver 2.1.1 and GRDB 7.11.1 remain source dependencies, pinned exactly: they
are not compiled into each MiMiKits archive. Their binary compatibility across
compiler versions is not guaranteed by the private modules' library evolution mode.

## Selecting kits for a build

`Scripts/BinaryPackages/MiMiKits.revision` pins the intended source commit.
`BinaryPackages/MiMiKits.revision` records the commit behind the public manifests.
Generate that second file with the manifests and commit them together.

Public releases require the private checkout and matching private HEAD, private
origin/master, source pin, public pin and published build metadata. The release
script synchronizes those inputs before stamping the app. It verifies the
published set again immediately before uploading the notarized DMG.

Only `MIMI_RELEASE_LOCAL_ONLY=1` permits isolated local archives for notarization.
That mode skips publication and leaves both repositories and public assets alone.
With a private checkout, `Scripts/build_debug.zsh` can still use the pinned local
archives. Opening the main project directly in Xcode uses the public manifests.

During package resolution the release script sets `core.fsmonitor=false` for
its Git subprocesses. A detached monitor can keep SwiftPM output pipes open
after Git exits, leaving Xcode waiting at “Resolve Package Graph”. The override
expires when the resolver returns and leaves the developer’s Git settings intact.

## Module ownership

File sorting is implemented in FileModelKit. NetworkKit owns HTTP web-interface
probing and share-enumeration result mapping. ArchiveKit owns format capability
rules for compression level selection and password support. The application keeps
UI presentation and interaction policies.

## Release package checks

Run `zsh Scripts/notarize_release.zsh --check-packages` for a read-only public
check. It queries the private remote, validates Xcode references and framework
links, downloads the public metadata, license and ZIPs anonymously, and compares
the revision, module list, SHA-256 checksums and archive set ID. A mismatch or
an unavailable download stops the check. It never signs, commits or publishes.

For a public release, prepare the app notes, clean app commit and local version
tag as usual. On MiMiKits master, commit changes or stage only reviewed files.
Unstaged and untracked private changes stop synchronization. Then run
`zsh Scripts/notarize_release.zsh <version>` with the four-part version.

1. The script commits staged private files, pushes MiMiKits by fast-forward and
   verifies origin/master. It refuses to roll the source pin back.
2. When revisions differ, it builds missing or stale kits and verifies the app
   without private sources. It uploads only the expected ZIPs, build metadata
   and license to a separate kits release, keeping the latest app release intact.
3. It verifies public downloads before committing both pins and generated SwiftPM
   manifests. A new local app tag follows that commit. The app branch is pushed
   before notarization. A failed notarization can therefore leave a published
   library set and synchronized branch, but no new DMG.
4. After notarization it checks the packages again. The remote version tag must
   resolve to the verified app commit before DMG upload. For an existing release,
   the tag update uses a lease to detect concurrent changes.

Retry with the same command after a transient failure. Existing kit releases are
verified and reused. Incomplete drafts and altered assets require inspection.
Public distribution refuses `MIMI_RELEASE_LOCAL_KITS=1`. For an unpublished
build use `MIMI_RELEASE_LOCAL_ONLY=1` with the private source revision pinned.

The legacy `release.zsh` ZIP uploader performs the same public checks before
building and uploading. It requires an existing matching app tag. Use
`Scripts/notarize_release.zsh` to synchronize packages.

## Repository checks

Run `zsh Scripts/check_repositories.zsh` for a read-only connectivity check.
The optional `Packages` checkout must have its own Git root. The check reports
index locks, local MiMiKits edits and differences from `MiMiKits.revision`.
A public checkout without `Packages` is supported.

Version stamping runs the quick check and reports warnings. Git cleanup and release
preflight run the full check. These scripts use `--repair` to remove untracked
`.DS_Store` files with a Finder signature from source folders and Git refs.
They skip nested repositories, symlinks, build outputs and app bundles.
AppleDouble files, Git locks and package lockfiles are never removed.
If an index lock persists, check for active Git operations before moving it.

## Maintainer build

On the maintainer’s Mac, with Git access to the private MiMiKits repository:

```zsh
zsh Scripts/rebuild_private_kits.zsh
```

This entry point rebuilds the private XCFrameworks from the exact commit in
`Scripts/BinaryPackages/MiMiKits.revision`, then compiles an isolated, source-free
copy of MiMiNavigator against those artifacts. It uses the local Git object if
available, or fetches the commit into an ignored bare repository. The active
branch and local edits in `Packages` are left untouched.

To incorporate a private-kit change, commit it in MiMiKits and update
`MiMiKits.revision` with that full hash before rebuilding. Make the source commit
available on the private remote before distributing the corresponding app
revision so other maintainers can fetch it. Normal app builds use the checked-in
binary wrappers.

The builder stages sources under ignored `build/binary-packages/work`, enables
library evolution for private modules, and packages only each module's own object
files plus its public Swift interface. It excludes private/package interfaces,
source files, debug symbol bundles, and third-party object files. Public API names
remain visible; binaries do not prevent reverse engineering.

Artifacts are in `build/binary-packages/artifacts`. `build-info.json` records the
compiler, source revision, source-content digest, and archive-set identifier.
The archive digest determines an immutable `kits-<identifier>` release tag.
Changing an archive requires a new identifier and regenerated SPM checksums.
The source revision identifies the commit used to stage the source. Verification
and wrapper generation reject artifacts that report a different revision.

The verification script copies tracked application files into an isolated folder,
omits `Packages` and `.gitmodules`, extracts the distributable ZIP archives, generates local binary package wrappers, and
builds using a separate DerivedData directory. It keeps the regular checkout and
running application intact. Run-time and UI testing are additional checks.

## Public delivery

The public wrappers live in `BinaryPackages/<module>/Package.swift`. Each has an
explicit dependency target so SwiftPM links its binary with the required modules
and open-source products without duplicating their implementation. All wrappers,
including ScannerKit and FileModelKit, download checksum-pinned archives.
Use the URL and checksum in each manifest to verify the exact artifact for
that checkout. The private source repository is only needed to rebuild the kits.

For manual recovery only, the equivalent publication steps are listed below.

1. Commit the MiMiKits source changes and complete the source-free local
   verification build.
2. Preview generated public manifests with `python3 Scripts/BinaryPackages/configure.py --stage`.
   Publish only `*.xcframework.zip` and `build-info.json`, plus the agreed license
   documents. Never upload the `work` directory.
3. Run `python3 Scripts/BinaryPackages/configure.py` to generate URL/checksum
   manifests and switch the project to `BinaryPackages`.
4. Test a clean clone with fresh dependency caches and anonymous
   access to every archive, then update the README build instructions.

## Local source development

Maintainers can clone the private MiMiKits repository into `Packages` with their
authorized GitHub account and run:

```zsh
zsh Scripts/use_source_packages.zsh
```

This is a local project-file override; do not commit it. To return to the checked-in
binary configuration without regenerating artifacts, restore only the project
file after preserving any unrelated project edits. A regular contributor needs
neither this command nor access to the private source checkout.
