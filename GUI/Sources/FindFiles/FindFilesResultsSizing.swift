import AppKit
import FindFilesKit
import SwiftUI

// MARK: - Results Content Measurement
@MainActor
enum FindFilesResultsSizing {
    private static let sizeFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter
    }()
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd.MM.yyyy HH:mm"
        return formatter
    }()

    // MARK: - Measure Columns
    static func measure(_ results: [FindFilesResult]) -> [String: CGFloat] {
        [
            "#": width([String(results.count)], minimum: 32, maximum: 65),
            "Name": width(results.map(\.fileName), minimum: 140, maximum: 650, name: true) + 24,
            "Location": width(results.map { displayedLocation(for: $0) }, minimum: 160, maximum: 650),
            "Date Mod.": width(results.map { formatDate($0.modifiedDate) }, minimum: 145, maximum: 180),
            "Size": width(results.map { formatSize($0.fileSize) }, minimum: 90, maximum: 160),
            "Match": width(results.map { matchText(for: $0) ?? L10n.FindFiles.noMatch }, minimum: 80, maximum: 420)
        ]
    }

    // MARK: - Display Values
    static func formatSize(_ bytes: Int64) -> String {
        sizeFormatter.string(fromByteCount: bytes)
    }

    static func formatDate(_ date: Date?) -> String {
        date.map(dateFormatter.string(from:)) ?? "–"
    }

    static func matchText(for result: FindFilesResult) -> String? {
        if result.isPasswordProtected { return L10n.FindFiles.passwordProtected }
        guard let context = result.matchContext else { return nil }
        return result.lineNumber.map { "L\($0): \(context)" } ?? context
    }

    // MARK: - Displayed Location
    static func displayedLocation(for result: FindFilesResult) -> String {
        let parentPath = result.fileURL.isFileURL
            ? (result.filePath as NSString).deletingLastPathComponent
            : result.fileURL.deletingLastPathComponent().absoluteString
        guard result.isInsideArchive else { return parentPath }
        let archiveName = result.archivePath.map { ($0 as NSString).lastPathComponent } ?? L10n.FindFiles.archive
        return "[\(archiveName)] \(parentPath)"
    }

    static func detailText(for result: FindFilesResult) -> String {
        if result.isPasswordProtected {
            return "\(L10n.FindFiles.passwordProtectedArchive)\n\(result.filePath)"
        }
        if result.isInsideArchive {
            return "\(L10n.FindFiles.insideArchive): \(result.archivePath ?? result.filePath)\n\(result.filePath)"
        }
        return result.filePath
    }

    // MARK: - Match Column State
    static func matchColumnVisibility(
        current: Visibility,
        autoHidden: Bool,
        hasDetails: Bool
    ) -> (visibility: Visibility, autoHidden: Bool) {
        if hasDetails && autoHidden { return (.visible, false) }
        if !hasDetails && current != .hidden { return (.hidden, true) }
        return (current, autoHidden)
    }

    // MARK: - Measure Text
    private static func width(_ strings: [String], minimum: CGFloat, maximum: CGFloat, name: Bool = false) -> CGFloat {
        let font = name
            ? NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            : NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        let measured = strings.lazy.map { ($0 as NSString).size(withAttributes: attributes).width }.max() ?? 0
        return min(maximum, max(minimum, ceil(measured) + 22))
    }
}

// MARK: - Results Column Fitting
@MainActor
enum FindFilesResultsColumnFit {
    // MARK: - Fit Visible Columns
    static func apply(to table: NSTableView, widths: [String: CGFloat]) {
        let columns = table.tableColumns.filter { !$0.isHidden }
        guard !columns.isEmpty else { return }
        table.columnAutoresizingStyle = .noColumnAutoresizing
        for column in columns {
            guard let natural = widths[column.title] else { continue }
            column.width = min(column.maxWidth, max(column.minWidth, natural))
        }
    }
}
