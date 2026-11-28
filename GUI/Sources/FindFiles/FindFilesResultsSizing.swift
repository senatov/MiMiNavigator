import AppKit
import FindFilesKit

// MARK: - Results Content Measurement
@MainActor
enum FindFilesResultsSizing {
    // MARK: - Measure Columns
    static func measure(_ results: [FindFilesResult]) -> [String: CGFloat] {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        let date = DateFormatter()
        date.dateFormat = "dd.MM.yyyy HH:mm"
        return [
            "#": width([String(results.count)], minimum: 32, maximum: 65),
            "Name": width(results.map(\.fileName), minimum: 140, maximum: 650, name: true) + 24,
            "Location": width(results.map { displayedLocation(for: $0) }, minimum: 160, maximum: 650),
            "Date Mod.": width(results.map { $0.modifiedDate.map(date.string(from:)) ?? "-" }, minimum: 145, maximum: 180),
            "Size": width(results.map { formatter.string(fromByteCount: $0.fileSize) }, minimum: 70, maximum: 120),
            "Match": width(results.map { result in
                if result.isPasswordProtected { return "🔒 Password protected" }
                guard let context = result.matchContext else { return "-" }
                return result.lineNumber.map { "L\($0): \(context)" } ?? context
            }, minimum: 60, maximum: 420)
        ]
    }
    // MARK: - Displayed Location
    static func displayedLocation(for result: FindFilesResult) -> String {
        let parentPath = result.fileURL.isFileURL
            ? (result.filePath as NSString).deletingLastPathComponent
            : result.fileURL.deletingLastPathComponent().absoluteString
        guard result.isInsideArchive else { return parentPath }
        let archiveName = (result.archivePath as NSString?)?.lastPathComponent ?? "archive"
        return "\u{1F4E6} [\(archiveName)] \(parentPath)"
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
