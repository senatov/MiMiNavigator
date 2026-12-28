# Third-Party Notices

This document describes third-party software used by MiMiNavigator. Swift package versions are taken from the committed `Package.resolved` file. Optional command-line tools are installed separately by the user and are not distributed inside the application bundle. The rlottie renderer is bundled with the application.

## Linked Swift packages

| Component | Resolved version | License | Source |
|---|---:|---|---|
| SwiftyBeaver | 2.1.1 | MIT | <https://github.com/SwiftyBeaver/SwiftyBeaver> |
| GRDB.swift | 7.11.1 | MIT | <https://github.com/groue/GRDB.swift> |
| SwiftNIO SSH security fork | 0.3.7 | Apache-2.0 | <https://github.com/Wellz26/swift-nio-ssh> |
| SwiftNIO | 2.105.3 | Apache-2.0 | <https://github.com/apple/swift-nio> |
| Swift Crypto | 3.15.1 | Apache-2.0 | <https://github.com/apple/swift-crypto> |
| Swift ASN.1 | 1.7.4 | Apache-2.0 | <https://github.com/apple/swift-asn1> |
| Swift Atomics | 1.3.1 | Apache-2.0 | <https://github.com/apple/swift-atomics> |
| Swift Collections | 1.7.5 | Apache-2.0 | <https://github.com/apple/swift-collections> |
| Swift Log | 1.17.2 | Apache-2.0 | <https://github.com/apple/swift-log> |
| Swift Subprocess | 1.0.2 | Apache-2.0 | <https://github.com/swiftlang/swift-subprocess> |
| Swift System | 1.8.1 | Apache-2.0 | <https://github.com/apple/swift-system> |
| BigInt | 6.0.1 | MIT | <https://github.com/attaswift/BigInt> |

The local Citadel package pins the SwiftNIO SSH security fork at 0.3.7. See the [Citadel provenance notes](Vendor/Citadel/UPSTREAM.md) for the relationship to Wellz26’s 0.4.0 and the ECDSA fix.

The complete license text for every linked package is available in the `LICENSE` or `LICENSE.txt` file at the corresponding source link. MIT and Apache-2.0 notices and attribution requirements remain applicable to redistributed binaries and source code.

## Vendored and adapted source components

Citadel is included as a local Swift package under [`Vendor/Citadel`](Vendor/Citadel), based on upstream release 0.12.1. The repository includes its [MIT license](Vendor/Citadel/LICENSE) and [fork revision and local patch details](Vendor/Citadel/UPSTREAM.md).

TelegramMessenger/rlottie is vendored at commit `53c9679069eb6b6513ccc3c892ef4f4a760658da` under `Vendor/rlottie` and built as a separate bundled executable for TGS and Lottie JSON rendering. Its main license is LGPL-2.1-or-later. The bundled source includes additional FreeType, Pixman, stb, and RapidJSON license terms, preserved in `Vendor/rlottie/licenses` and listed in `Vendor/rlottie/COPYING`. Source: <https://github.com/TelegramMessenger/rlottie>.

The compact toolbar sparkline is adapted from Hop: <https://github.com/antonyshakirov/hop>.

MIT License

Copyright (c) 2026 Anton Shakirov

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

## Optional external tools

| Component | Purpose | License | Source |
|---|---|---|---|
| 7-Zip | Extended archive formats | LGPL-2.1-or-later and BSD-3-Clause | <https://7-zip.org> |
| Git | Repository status | GPL-2.0-only | <https://git-scm.com> |
| LZ4 CLI | LZ4 archive filter | GPL-2.0-or-later | <https://lz4.org> |
| Zstandard | Zstandard archive filter | BSD-3-Clause or GPL-2.0 | <https://facebook.github.io/zstd/> |
| lzop | LZO and TAR.LZO creation and extraction | GPL-2.0-or-later | <https://www.lzop.org/> |
| RAR / UnRAR | Separately installed RAR writer and reader | RARLAB license terms | <https://www.rarlab.com/download.htm> |
| unar | RAR and legacy archive extraction | LGPL-2.1-or-later | <https://theunarchiver.com/command-line> |
| sshpass | Non-interactive SSH password authentication | GPL-2.0-only | <https://sourceforge.net/projects/sshpass/> |
| FFmpeg and ffprobe | Media conversion and inspection | GPL/LGPL, depending on build | <https://ffmpeg.org/legal.html> |
| Zed / Zed Preview | Optional file and directory comparison, installed separately | GPL-3.0 | <https://github.com/zed-industries/zed> |
| Supergif | Optional short video GIF encoder, installed separately | No license specified upstream | <https://github.com/jordanful/supergif> |
| gifski | High-quality GIF encoding | AGPL-3.0-only | <https://gif.ski> |
| cwebp (libwebp) | WebP still-image and Telegram static-sticker encoding | BSD-3-Clause | <https://developers.google.com/speed/webp> |
| KDiff3 | File and directory comparison | GPL-2.0-or-later | <https://apps.kde.org/kdiff3/> |

MiMiNavigator only discovers and launches these separately installed programs. Their executables are not linked into or bundled with MiMiNavigator.

## Apple platform technologies

SwiftUI, AppKit, CryptoKit, SQLite, VideoToolbox, ImageIO, Network, Uniform Type Identifiers, Quick Look, and other Apple SDK frameworks are platform components governed by the applicable Apple SDK terms. They are not third-party packages shipped by this repository.
