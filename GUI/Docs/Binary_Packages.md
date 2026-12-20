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

When the pins differ, `Scripts/notarize_release.zsh` builds from verified local
archives in an isolated release checkout. Missing or stale local artifacts
trigger a rebuild from the pinned commit and source-free verification. A failed
rebuild stops the release. The script leaves public download URLs unchanged.
With a private checkout, `Scripts/build_debug.zsh` also uses the pinned archives.
Opening the main project directly in Xcode still uses the public manifests.
Publishing a DMG does not publish new library archives or change those manifests.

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

Run `zsh Scripts/notarize_release.zsh --check-packages` to exercise the package
checks without stamping a version, signing, notarizing or publishing. A normal
release performs these checks before reserving a build number. The checks cover
the private checkout when present, the revision pin, wrapper targets, Xcode
package references, app product dependencies and framework links. When using
local artifacts, the script checks their build metadata and hashes, generates
isolated wrappers and checks the resulting release project again.

A dirty private checkout or a mismatched pin stops the release with Git guidance.
Review the changes before committing. The script never commits arbitrary work
or pushes the private repository. A warning about remote-tracking branches
reflects local Git data. Confirm the private revision is available to other
maintainers before distribution. SwiftPM checks remote downloads during resolution.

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

To publish a replacement artifact set:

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
