// AboutDependencyCatalog.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Third-party components presented by the About window.

import Foundation

// MARK: - AboutDependency
struct AboutDependency: Identifiable {
    let name: String
    let description: String
    let url: String
    let license: String
    var id: String { name }
}

// MARK: - AboutDependencyCatalog
enum AboutDependencyCatalog {
    static let libraries = [
        AboutDependency(name: "GRDB.swift", description: "SQLite persistence and schema migrations", url: "https://github.com/groue/GRDB.swift", license: "MIT"),
        AboutDependency(name: "SwiftyBeaver", description: "Structured application logging", url: "https://github.com/SwiftyBeaver/SwiftyBeaver", license: "MIT"),
        AboutDependency(name: "Citadel", description: "High-level SSH and SFTP client", url: "https://github.com/orlandos-nl/Citadel", license: "MIT"),
        AboutDependency(name: "SwiftNIO SSH security fork", description: "SSH transport with CVE-2026-43798 fix", url: "https://github.com/Wellz26/swift-nio-ssh", license: "Apache-2.0"),
        AboutDependency(name: "SwiftNIO", description: "Asynchronous networking foundation", url: "https://github.com/apple/swift-nio", license: "Apache-2.0"),
        AboutDependency(name: "Swift Crypto & ASN.1", description: "Cryptographic and ASN.1 primitives", url: "https://github.com/apple/swift-crypto", license: "Apache-2.0"),
        AboutDependency(name: "BigInt", description: "Arbitrary-precision integers used by SSH", url: "https://github.com/attaswift/BigInt", license: "MIT"),
        AboutDependency(name: "Hop Sparkline", description: "Adapted compact resource graph", url: "https://github.com/antonyshakirov/hop", license: "MIT"),
        AboutDependency(name: "TelegramMessenger/rlottie", description: "Bundled TGS and Lottie frame renderer", url: "https://github.com/TelegramMessenger/rlottie", license: "LGPL-2.1+"),
        AboutDependency(name: "Swift Collections, Atomics, Log & System", description: "Supporting Swift server and systems packages", url: "https://github.com/apple", license: "Apache-2.0"),
        AboutDependency(name: "Swift Subprocess", description: "Process execution support", url: "https://github.com/swiftlang/swift-subprocess", license: "Apache-2.0")
    ]

    static let externalTools = [
        AboutDependency(name: "7-Zip", description: "Optional extended archive support", url: "https://7-zip.org", license: "LGPL/BSD"),
        AboutDependency(name: "LZ4", description: "Optional LZ4 archive filter", url: "https://lz4.org", license: "GPL-2.0+"),
        AboutDependency(name: "Zstandard", description: "Optional Zstandard archive filter", url: "https://facebook.github.io/zstd/", license: "BSD-3-Clause or GPL-2.0"),
        AboutDependency(name: "Git", description: "Optional repository status", url: "https://git-scm.com", license: "GPL-2.0"),
        AboutDependency(name: "lzop", description: "Optional LZO compression and extraction", url: "https://www.lzop.org/", license: "GPL-2.0+"),
        AboutDependency(name: "RAR / UnRAR", description: "Optional RARLAB command-line tools", url: "https://www.rarlab.com/download.htm", license: "RARLAB terms"),
        AboutDependency(name: "unar", description: "Optional RAR and legacy archive extraction", url: "https://theunarchiver.com/command-line", license: "LGPL-2.1+"),
        AboutDependency(name: "sshpass", description: "Optional password authentication helper", url: "https://sourceforge.net/projects/sshpass/", license: "GPL-2.0"),
        AboutDependency(name: "FFmpeg & ffprobe", description: "Optional media conversion and inspection", url: "https://ffmpeg.org/legal.html", license: "GPL/LGPL"),
        AboutDependency(name: "Supergif", description: "Optional video-to-GIF encoder for clips up to 30 seconds; uses FFmpeg and ffprobe", url: "https://github.com/jordanful/supergif", license: "External CLI • license unspecified"),
        AboutDependency(name: "gifski", description: "Optional high-quality GIF encoder", url: "https://gif.ski", license: "AGPL-3.0"),
        AboutDependency(name: "cwebp", description: "Optional WebP sticker encoder", url: "https://developers.google.com/speed/webp", license: "BSD-3-Clause"),
        AboutDependency(name: "Zed / Zed Preview", description: "Optional file and recursive directory comparison", url: "https://zed.dev/", license: "GPL-3.0"),
        AboutDependency(name: "KDiff3 & external diff tools", description: "Optional file and directory comparison", url: "https://apps.kde.org/kdiff3/", license: "Various")
    ]
}
