# Supported Archive Formats

## Verification after packing

In **Settings → Archives → Verify after packing**, select a format to configure its test. Pack, Quick Compress, Temp-Backup and repacking test the closed file in the background. The standard test is mandatory. ZIP and CBZ use `unzip -t`, TAR readers stream the contents to the null device, and 7-Zip and RAR use their test commands. Raw streams use their decompressor. Install `xz` for raw Lzip verification. TAR has no per-file payload checksum.

Choose **Standard + 7-Zip** for an additional test where 7-Zip supports the format. **Standard + custom tool** runs a trusted executable with the staged archive path as its only argument. Use a wrapper for extra flags. It receives no password and must finish with status zero without modifying the archive.

A missing verifier, cancellation or failed test blocks publication, replacement and source recycling. Failed repacks keep the editing session open. To preserve encryption, save edited protected archives as a new password-protected archive.

## Format Categories

### Standard Archives (native macOS tools)
| Extension | Extract | Repack |
|-----------|---------|--------|
| `.zip` | ✅ unzip | ✅ zip |
| `.cbz` | ✅ unzip | ✅ zip |
| `.tar` | ✅ tar | ✅ tar |
| `.tar.gz` / `.tgz` | ✅ tar -z | ✅ tar -z |
| `.tar.bz2` / `.tbz` / `.tbz2` | ✅ tar -j | ✅ tar -j |
| `.tar.xz` / `.txz` | ✅ tar -J | ✅ tar -J |
| `.tar.lzma` / `.tlz` | ✅ tar (auto) | ✅ tar (auto) |
| `.gz` / `.gzip` | ✅ | Single-file creation |
| `.bz2` / `.bzip2` | ✅ | Single-file creation |
| `.xz` | ✅ | Single-file creation |
| `.lzma` | ✅ | Single-file creation |
| .Z | ✅ | Single-file creation |

### Modern compression

Open **Settings → External Tools → Set Up Tools** to install the missing filters. For manual installation, run `brew install lz4 zstd lzop` and click **Re-check**.

| Extensions | External filter |
|-----------|-----------------|
| `.tar.zst`, `.zst`, `.zstd` | Zstandard (`zstd`) |
| `.tar.lz4`, `.lz4` | LZ4 (`lz4`) |
| `.tar.lzo`, `.lzo` | LZO (`lzop`) |
| `.tar.lz`, `.lz` | BSD tar lzip support |

### 7-Zip Native
| Extension | Extract | Repack |
|-----------|---------|--------|
| `.7z` | ✅ 7z | ✅ 7z |

### RAR and Legacy Archives
| Extension | Description | Browse and Extract | Create | Repack |
|-----------|-------------|--------------------|--------|--------|
| `.rar` | RAR archive | `unrar`, `unar`, or `7zz` | `rar` | — |
| `.arc` | ARC archive | `unar` | — | — |
| `.zoo` | ZOO archive | `unar` | — | — |

ZIP and TAR work without Homebrew. For additional formats, open **Settings → External Tools**. On a shared Mac, the Homebrew owner can run `brew install sevenzip unar` from their account. Choose **Check Tools** in your account afterward. MiMiNavigator does not request the owner's password.

### Additional read/extract formats (via 7-Zip)

These formats can be inspected or extracted when an installed 7-Zip build supports
them. Do not assume a reader can create or repack the same format.

| Extensions | Format family |
|------------|---------------|
| `.cab`, `.arj`, `.lha`, `.lzh`, `.ace`, `.sit`, `.sitx` | Legacy archives |
| `.rpm`, `.deb`, `.cpio`, `.xar` | Software packages |
| `.wim`, `.swm`, `.squashfs`, `.cramfs` | System and filesystem images |
| `.dmg`, `.pkg`, `.iso`, `.img`, `.vhd`, `.vmdk` | Disk images and installers |
| `.jar`, `.war`, `.ear`, `.aar`, `.apk` | Application packages |

Installer, disk-image and application-package formats open in their normal system
handler by default; extract them through the context menu. For write operations
choose a supported creation format such as ZIP, TAR or 7z.

## Dependencies

| Tool | Used For | Source |
|------|----------|--------|
| `/usr/bin/unzip` | ZIP extraction | Built-in macOS |
| `/usr/bin/zip` | ZIP repacking | Built-in macOS |
| `/usr/bin/tar` | TAR family (libarchive) | Built-in macOS |
| `unar` / `lsar` | RAR, ARC and ZOO support | `brew install unar` |
| `rar` / `unrar` | RAR creation and extraction | [RARLAB command-line tools](https://www.rarlab.com/download.htm) |
| `7z` / `7zz` | Everything else | `brew install sevenzip` |

---

## Fallback Strategy

1. ZIP and CBZ use macOS `unzip`. Encrypted archives and unreadable ZIP variants use 7-Zip.
2. TAR uses macOS `tar`, with a retry via 7-Zip if needed.
3. RAR uses the first installed extractor in this order: `unrar`, `unar`, 7-Zip.
4. ARC and ZOO use `unar`. MiMiNavigator offers to install it when opening one of these archives without the tool.
5. Other formats use 7-Zip.

RAR creation appears in the Pack dialog when the official `rar` executable is available in
`~/.local/bin`, `/opt/homebrew/bin` or `/usr/local/bin`. Download it independently from
[RARLAB](https://www.rarlab.com/download.htm); it is not included in the app or
its DMG. For a per-user installation, place the executable in `~/.local/bin`
and select **Re-check** in External Tools. Do not copy it to `/usr/bin`.
RAR requires its own [license](https://www.rarlab.com/license.htm). RAR extraction
does not require the writer; an installed unrar, unar or 7-Zip can read it.
