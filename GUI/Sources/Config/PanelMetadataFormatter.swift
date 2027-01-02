// PanelMetadataFormatter.swift
// MiMiNavigator

import FileModelKit
import Foundation

// MARK: - Panel Metadata Formatter
@MainActor
enum PanelMetadataFormatter {
    private static var dateFormatters: [String: DateFormatter] = [:]
    private static let fileSizeFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowsNonnumericFormatting = false
        return formatter
    }()

    // MARK: - Format Size
    static func size(_ bytes: Int64, format: String?, alwaysKB: Bool = false) -> String {
        guard bytes >= 0 else { return "—" }
        if alwaysKB {
            let value = bytes / 1_024 + (bytes % 1_024 == 0 ? 0 : 1)
            return "\(value) KB"
        }
        switch format {
        case "bytes":
            return "\(bytes.formatted()) B"
        case "decimal", "binary":
            if bytes == 0 { return "0 B" }
            let base = format == "decimal" ? 1_000.0 : 1_024.0
            let units = ["B", "KB", "MB", "GB", "TB", "PB"]
            var value = Double(bytes)
            var unit = 0
            while value >= base && unit < units.count - 1 {
                value /= base
                unit += 1
            }
            if unit == 0 { return "\(bytes) B" }
            let number = value.formatted(.number.precision(.fractionLength(0...1)))
            return "\(number) \(units[unit])"
        default:
            return fileSizeFormatter.string(fromByteCount: bytes)
        }
    }

    // MARK: - Format Panel File Size
    static func size(for file: CustomFile, format: String?, alwaysKB: Bool = false) -> String {
        let formatted = size(file.displaySize, format: format, alwaysKB: alwaysKB)
        guard file.isDirectory, !file.sizeIsExact,
              (file.cachedDirectorySize != nil || file.cachedShallowSize != nil),
              file.displaySize >= 0
        else { return formatted }
        return "~\(formatted)"
    }

    // MARK: - Format Date
    static func date(_ date: Date?, format: String) -> String {
        guard let date else { return "" }
        if let formatter = dateFormatters[format] { return formatter.string(from: date) }
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.timeZone = .autoupdatingCurrent
        switch format {
        case "short": formatter.dateFormat = "dd.MM.yy HH:mm"
        case "long": formatter.dateFormat = "dd.MM.yyyy HH:mm"
        case "seconds": formatter.dateFormat = "dd.MM.yyyy HH:mm:ss"
        case "dateOnly": formatter.dateFormat = "dd.MM.yyyy"
        case "relative":
            formatter.dateStyle = .short
            formatter.timeStyle = .short
            formatter.doesRelativeDateFormatting = true
        case "iso":
            formatter.dateFormat = "yyyy-MM-dd HH:mm"
        default:
            // System format: fixed numeric pattern with a FULL year and 24-hour
            // time. Locale-driven styles (.short/.medium) render 2-digit years
            // or month names / AM-PM depending on locale — not acceptable here.
            formatter.dateFormat = "dd.MM.yyyy HH:mm"
        }
        dateFormatters[format] = formatter
        return formatter.string(from: date)
    }
}
