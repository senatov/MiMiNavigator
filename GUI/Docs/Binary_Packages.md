# Binary MiMiKits distribution

## Status

The distribution pipeline builds private MiMiKits modules as individual static
XCFrameworks. On 2026-09-12 the application built successfully from an isolated
copy with no private Packages directory, using the extracted ZIP artifacts.
On 2026-10-30, a separate clean clone without `Packages` resolved its dependencies
into a fresh package directory and built the Debug app with Xcode 27.2 on macOS
27.2. That run used the checked-in local `ScannerKit.xcframework` and downloaded
the other binary targets. All ten release-archive URLs also returned HTTP 200
to unauthenticated HEAD requests from this host. The run did not rebuild the
private libraries from source or test access from another network.
The grouped sorting regression test also passed. The v0.9.1.2 public wrappers reference binary release
`kits-3f53511a20cf81ff`, built from MiMiKits commit `d43e581`. Its assets must
be reachable before a clean public checkout can resolve them. Runtime and UI
behavior remain separate from build verification.

Current development builds and newly generated XCFrameworks target macOS 27 or newer. Their SwiftPM manifests require Swift tools 6.4 (Xcode 27). The v0.9.1.2 binaries above remain the final macOS 26-compatible release artifacts; changing wrapper manifests does not change those published binaries.

The first artifact set targeted Apple Silicon (arm64), macOS 26 or newer for both
the libraries and the application. It was built with Xcode 27 beta
(27A5252f), Swift 6.4. Earlier Xcode versions are not verified. Build future public
artifacts with the oldest supported compiler and test that compiler explicitly.
SwiftyBeaver 2.1.1 and GRDB 7.11.1 remain source dependencies, pinned exactly: they
are not compiled into each MiMiKits archive. Their binary compatibility across
compiler versions is not guaranteed by the private modules' library evolution mode.

## Module ownership

File sorting is implemented in FileModelKit. NetworkKit owns HTTP web-interface
probing and share-enumeration result mapping. ArchiveKit owns format capability
rules for compression level selection and password support. The application keeps
UI presentation and interaction policies.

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
and open-source products without duplicating their implementation. Most current
wrappers download checksum-pinned archives hosted as MiMiNavigator release assets.
The public wrapper manifests specify the current archive URLs and checksums.
They currently point to [`kits-9fcb9a8a53d70322`](https://github.com/senatov/MiMiNavigator/releases/tag/kits-9fcb9a8a53d70322).
A clean checkout can resolve these ZIPs without the private source repository. ScannerKit and FileModelKit use
checked-in XCFrameworks while their updated release archives are pending.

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
