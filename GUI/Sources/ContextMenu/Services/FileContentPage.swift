import Foundation

// MARK: - File Content Page
nonisolated struct FileContentPage: Sendable {
    // MARK: - Format
    enum Format: String, Sendable {
        case text = "Text"
        case hex = "Hex"
    }
    static let pageSize = 16384
    let content: String
    let size: UInt64

    // MARK: - Read One Page
    init(url: URL, offset: UInt64, format: Format) throws {
        guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        try self.init(handle: handle, size: handle.seekToEnd(), offset: offset, format: format)
    }

    // MARK: - Render Page from Open File
    private init(handle: FileHandle, size: UInt64, offset: UInt64, format: Format) throws {
        self.size = size
        try handle.seek(toOffset: offset)
        let bytes = Array(try handle.read(upToCount: Self.pageSize + 3) ?? Data())
        switch format {
        case .text:
            var start = 0
            var end = min(bytes.count, Self.pageSize)
            // Keep a UTF-8 scalar crossing a page boundary on its starting page.
            while offset > 0 && start < min(3, end) && bytes[start] & 0xc0 == 0x80 { start += 1 }
            while end < bytes.count && bytes[end] & 0xc0 == 0x80 { end += 1 }
            content = String(decoding: bytes[start..<end], as: UTF8.self).replacingOccurrences(of: "\0", with: "␀")
        case .hex:
            content = Self.dumpBytes(bytes.prefix(Self.pageSize), offset: offset)
        }
    }

    private static let digits = (0...255).map { String(format: "%02X", $0) }

    // MARK: - Hex and ASCII
    private static func dumpBytes(_ bytes: ArraySlice<UInt8>, offset: UInt64) -> String {
        var rows = [String]()
        for index in stride(from: 0, to: bytes.count, by: 16) {
            let row = bytes[index..<min(index + 16, bytes.count)]
            let hex = row.map { digits[Int($0)] }.joined(separator: " ")
            let ascii = String(decoding: row.map { (32...126).contains($0) ? $0 : 46 }, as: UTF8.self)
            let address = String(format: "%012llX", offset + UInt64(index))
            rows.append(address + "  " + hex.padding(toLength: 49, withPad: " ", startingAt: 0) + ascii)
        }
        return rows.joined(separator: "\n")
    }
}

extension FileContentPage {
    // MARK: - Temporary Text Representation
    nonisolated static func temporaryCopy(of url: URL, format: Format) throws -> URL {
        guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        let source = try FileHandle(forReadingFrom: url)
        defer { try? source.close() }
        let size = try source.seekToEnd()
        let manager = FileManager.default
        let directory = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        do {
            let name = String(url.lastPathComponent.unicodeScalars.prefix(48))
            let output = directory.appendingPathComponent(name + "." + format.rawValue.lowercased() + ".txt")
            try Data().write(to: output)
            let handle = try FileHandle(forWritingTo: output)
            defer { try? handle.close() }
            var offset: UInt64 = 0
            while offset < size {
                let page = try FileContentPage(handle: source, size: size, offset: offset, format: format)
                if offset > 0 && format == .hex { try handle.write(contentsOf: Data([10])) }
                try handle.write(contentsOf: Data(page.content.utf8))
                offset += UInt64(pageSize)
            }
            return output
        } catch {
            try? manager.removeItem(at: directory)
            throw error
        }
    }
}
