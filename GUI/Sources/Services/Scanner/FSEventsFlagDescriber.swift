// FSEventsFlagDescriber.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: FSEventStreamEventFlags description helpers for logging.

import CoreServices
import Foundation

// MARK: - FSEvents Flag Describer
enum FSEventsFlagDescriber {
    // MARK: - Describe Flags
    static func describe(_ flags: [FSEventStreamEventFlags]) -> String {
        var descriptions: [String] = []
        for flag in flags {
            var parts: [String] = []
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagMustScanSubDirs) != 0 { parts.append("MustScanSubDirs") }
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagUserDropped) != 0 { parts.append("UserDropped") }
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagKernelDropped) != 0 { parts.append("KernelDropped") }
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagRootChanged) != 0 { parts.append("RootChanged") }
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagItemCreated) != 0 { parts.append("Created") }
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagItemRemoved) != 0 { parts.append("Removed") }
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagItemModified) != 0 { parts.append("Modified") }
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagItemRenamed) != 0 { parts.append("Renamed") }
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagItemIsDir) != 0 { parts.append("IsDir") }
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagItemIsFile) != 0 { parts.append("IsFile") }
            if flag & FSEventStreamEventFlags(kFSEventStreamEventFlagItemIsSymlink) != 0 { parts.append("IsSymlink") }
            descriptions.append(parts.isEmpty ? "0x\(String(flag, radix: 16))" : parts.joined(separator: "|"))
        }
        return descriptions.joined(separator: ",")
    }

    // MARK: - Requires Full Rescan
    static func requiresFullRescan(_ flags: [FSEventStreamEventFlags]) -> Bool {
        let rescanFlags = FSEventStreamEventFlags(
            kFSEventStreamEventFlagMustScanSubDirs
                | kFSEventStreamEventFlagUserDropped
                | kFSEventStreamEventFlagKernelDropped
                | kFSEventStreamEventFlagRootChanged
        )
        return flags.contains { $0 & rescanFlags != 0 }
    }
}
