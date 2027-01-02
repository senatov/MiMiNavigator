// MountedVolumeCatalog.swift
// MiMiNavigator
//
// Description: getfsstat(MNT_NOWAIT) snapshot without external-volume probes.

import Darwin
import Foundation

// MARK: - Mounted Volume Info
struct MountedVolumeInfo: Sendable {
    let url: URL
    let name: String
    let filesystem: String
    let isInternal: Bool
    let isRemovable: Bool
    let isLocal: Bool
    let freeBytes: Int64?
    let totalBytes: Int64?
}

// MARK: - Mounted Volume Catalog
enum MountedVolumeCatalog {
    static func fetch() -> [MountedVolumeInfo] {
        let count = getfsstat(nil, 0, MNT_NOWAIT)
        guard count > 0 else { return [] }
        let capacity = Int(count) + 16
        let buffer = UnsafeMutablePointer<statfs>.allocate(capacity: capacity)
        defer { buffer.deallocate() }
        memset(buffer, 0, capacity * MemoryLayout<statfs>.stride)
        let received = getfsstat(buffer, Int32(capacity * MemoryLayout<statfs>.stride), MNT_NOWAIT)
        guard received > 0 else { return [] }
        let items = (0..<Int(received)).map { buffer[$0] }
        let rootDevice = items.first(where: { string(from: $0.f_mntonname) == "/" }).map { string(from: $0.f_mntfromname) }
        let rootDisk = rootDevice.flatMap { diskIdentifier(from: $0) }
        let rootName = internalRootName()
        return items.compactMap { item in
            makeInfo(from: item, rootDisk: rootDisk, rootName: rootName)
        }
    }

    // MARK: - Mount Entry Conversion
    private static func makeInfo(from item: statfs, rootDisk: String?, rootName: String) -> MountedVolumeInfo? {
        let mountPoint = string(from: item.f_mntonname)
        guard mountPoint == "/" || mountPoint.hasPrefix("/Volumes/") else { return nil }
        guard !mountPoint.hasPrefix("/Volumes/.") else { return nil }
        let device = string(from: item.f_mntfromname)
        let disk = diskIdentifier(from: device)
        let name = mountPoint == "/" ? rootName : URL(fileURLWithPath: mountPoint).lastPathComponent
        guard !name.isEmpty else { return nil }
        return MountedVolumeInfo(
            url: URL(fileURLWithPath: mountPoint, isDirectory: true),
            name: name,
            filesystem: string(from: item.f_fstypename),
            isInternal: disk != nil && disk == rootDisk,
            isRemovable: item.f_flags & UInt32(MNT_REMOVABLE) != 0,
            isLocal: item.f_flags & UInt32(MNT_LOCAL) != 0,
            freeBytes: scaledBytes(blocks: item.f_bavail, blockSize: item.f_bsize),
            totalBytes: scaledBytes(blocks: item.f_blocks, blockSize: item.f_bsize)
        )
    }

    // MARK: - Internal Root Name
    private static func internalRootName() -> String {
        let root = URL(fileURLWithPath: "/", isDirectory: true)
        let values = try? root.resourceValues(forKeys: [.volumeNameKey])
        if let name = values?.volumeName, !name.isEmpty { return name }
        return "System"
    }

    // MARK: - Device Identity
    private static func diskIdentifier(from device: String) -> String? {
        guard let range = device.range(of: #"^/dev/disk[0-9]+"#, options: .regularExpression) else { return nil }
        return String(device[range])
    }

    // MARK: - Capacity Conversion
    private static func scaledBytes(blocks: UInt64, blockSize: UInt32) -> Int64? {
        let result = Int64(clamping: blocks).multipliedReportingOverflow(by: Int64(blockSize))
        return result.overflow ? nil : result.partialValue
    }

    // MARK: - C String Conversion
    private static func string<Value>(from value: Value) -> String {
        var value = value
        return withUnsafePointer(to: &value) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: MemoryLayout<Value>.size) { characters in
                String(cString: characters)
            }
        }
    }
}
