// ColumnAutoFitMeasurer.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.

import AppKit
import FileModelKit
import Foundation

// MARK: - Column Auto Fit Measurer
@MainActor
enum ColumnAutoFitMeasurer {
    private static let correctiveClippingThreshold: CGFloat = 0.15

    // MARK: - Rendered Content Signature
    static func renderedContentSignature(columns: [ColumnID], files: [CustomFile]) -> Int {
        var hasher = Hasher()
        hasher.combine(files.count)
        for column in [ColumnID.name] + columns {
            hasher.combine(column.rawValue)
            let (texts, _) = textSamples(column, files: files)
            for text in texts { hasher.combine(text) }
        }
        return hasher.finalize()
    }

    // MARK: - Content Width
    static func contentWidth(for column: ColumnID, files: [CustomFile], nameExtraWidths: [CGFloat] = []) -> CGFloat {
        if column == .name, !nameExtraWidths.isEmpty {
            return nameContentWidth(files: files, extraWidths: nameExtraWidths)
        }
        return measure(column, files: files).width
    }

    // MARK: - Column measurement
    struct Measurement {
        let width: CGFloat
        let corrected: CGFloat
        let needsCorrection: Bool
    }

    // MARK: - Use one set of rendered widths for fitting and clipping detection
    static func measure(_ column: ColumnID, files: [CustomFile]) -> Measurement {
        let start = ContinuousClock.now
        defer {
            let elapsed = start.duration(to: .now)
            if elapsed >= .milliseconds(30) {
                log.warning("[AutoFit] slow column=\(column.rawValue) files=\(files.count) elapsed=\(elapsed)")
            }
        }
        let (texts, font) = textSamples(column, files: files)
        let widths = measuredTextWidths(texts.filter(isRealContent), font: font)
        guard !widths.isEmpty else {
            let fallback = fallbackWidth(for: column)
            return Measurement(width: fallback, corrected: fallback, needsCorrection: false)
        }
        let fitted = fittedContentWidth(for: column, measuredWidths: widths)
        let width = clamped(width: fitted, column: column, meaningfulCount: widths.count, totalCount: texts.count)
        guard column != .name else { return Measurement(width: width, corrected: width, needsCorrection: false) }
        let clipped = widths.count {
            requiredContentWidth(for: column, measuredWidth: $0) > width + ColumnAutoFitMetrics.edgeAlignmentEpsilon
        }
        let safe = requiredContentWidth(for: column, measuredWidth: clippingSafePercentileWidth(widths))
        let corrected = clamped(width: safe, column: column, meaningfulCount: widths.count, totalCount: texts.count)
        return Measurement(width: width, corrected: corrected, needsCorrection: CGFloat(clipped) / CGFloat(widths.count) > correctiveClippingThreshold)
    }

    // MARK: - Tree Name Content Width
    private static func nameContentWidth(files: [CustomFile], extraWidths: [CGFloat]) -> CGFloat {
        let samples = sampledNameSamples(files: files, extraWidths: extraWidths)
        let meaningfulSamples = samples.filter { isRealContent($0.file.nameStr) }
        guard !meaningfulSamples.isEmpty else { return fallbackWidth(for: .name) }
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 14, weight: .light)]
        let widths = meaningfulSamples.map { sample in
            (sample.file.nameStr as NSString).size(withAttributes: attributes).width + sample.extraWidth
        }
        let fittedWidth = fittedContentWidth(for: .name, measuredWidths: widths)
        let width = clamped(width: fittedWidth, column: .name, meaningfulCount: meaningfulSamples.count, totalCount: samples.count)
        log.verbose("[AutoFit] contentWidth tree-name \(ColumnAutoFitLayout.pt(width))")
        return width
    }

    // MARK: - Fitted Content Width
    private static func fittedContentWidth(for column: ColumnID, measuredWidths: [CGFloat]) -> CGFloat {
        switch column {
        case .name:
            return nameContentWidth(measuredWidths)
        case .owner:
            return ownerContentWidth(measuredWidths)
        default:
            return percentileContentWidth(measuredWidths, for: column)
        }
    }

    // MARK: - Percentile Content Width
    /// 85th-percentile of trimmed widths + insets + per-column reserve.
    /// Simple, predictable, tight fit without bloating short columns.
    private static func percentileContentWidth(_ measuredWidths: [CGFloat], for column: ColumnID) -> CGFloat {
        let trimmed = trimmedWidths(measuredWidths, trimFraction: 0.10)
        guard !trimmed.isEmpty else { return ColumnAutoFitMetrics.emptyColumnWidth }
        let sorted = trimmed.sorted()
        let p85Index = min(Int(ceil(Double(sorted.count) * 0.85)) - 1, sorted.count - 1)
        let percentileWidth = sorted[max(0, p85Index)]
        let extraWidth = ColumnWidthPolicy.extraReserveWidth(for: column)
        return ceil(percentileWidth + renderedContentInsetWidth(for: column) + extraWidth)
    }

    // MARK: - Name Content Width
    private static func nameContentWidth(_ measuredWidths: [CGFloat]) -> CGFloat {
        ceil(percentileContentWidth(measuredWidths, for: .name) + ColumnAutoFitMetrics.nameIconAndInsetWidth)
    }

    // MARK: - Owner Content Width
    private static func ownerContentWidth(_ measuredWidths: [CGFloat]) -> CGFloat {
        guard let maximumWidth = measuredWidths.max() else { return ColumnAutoFitMetrics.emptyColumnWidth }
        return ceil(maximumWidth + 2 * ColumnAutoFitMetrics.measuredContentInset + ColumnAutoFitMetrics.ownerColumnInsetBoost)
    }

    // MARK: - Required Content Width
    private static func requiredContentWidth(for column: ColumnID, measuredWidth: CGFloat) -> CGFloat {
        switch column {
        case .name:
            return ceil(measuredWidth + 2 * ColumnAutoFitMetrics.measuredContentInset + ColumnAutoFitMetrics.nameIconAndInsetWidth)
        case .owner:
            return ceil(measuredWidth + 2 * ColumnAutoFitMetrics.measuredContentInset + ColumnAutoFitMetrics.ownerColumnInsetBoost)
        default:
            return ceil(measuredWidth + renderedContentInsetWidth(for: column) + ColumnWidthPolicy.extraReserveWidth(for: column))
        }
    }

    // MARK: - Rendered Content Insets
    static func renderedContentInsetWidth(for column: ColumnID) -> CGFloat {
        let padding = column.contentPadding.leading + column.contentPadding.trailing
        return max(2 * ColumnAutoFitMetrics.measuredContentInset, padding + ColumnAutoFitMetrics.textRenderingReserve)
    }

    // MARK: - Clamp Width
    private static func clamped(width: CGFloat, column: ColumnID, meaningfulCount: Int, totalCount: Int) -> CGFloat {
        guard column != .name else { return max(width, ColumnAutoFitMetrics.emptyColumnWidth) }
        let floor = minimumAutoFitWidth(for: column)
        var clampedWidth = width.clamped(to: floor...ColumnWidthPolicy.effectiveMaxWidth(for: column))
        if column == .size && meaningfulCount < totalCount {
            clampedWidth = max(clampedWidth, ColumnWidthPolicy.sizeColumnFallbackWidth())
        }
        return clampedWidth
    }

    // MARK: - Fallback Width
    private static func fallbackWidth(for column: ColumnID) -> CGFloat {
        if column == .size {
            let fallback = ColumnWidthPolicy.sizeColumnFallbackWidth()
            log.verbose("[AutoFit] contentWidth \(column.rawValue) fallback=\(ColumnAutoFitLayout.pt(fallback))")
            return max(fallback, minimumAutoFitWidth(for: column))
        }
        if column.isDateColumn {
            log.verbose("[AutoFit] contentWidth \(column.rawValue) empty date fallback")
            return max(column.defaultWidth, minimumAutoFitWidth(for: column))
        }
        log.verbose("[AutoFit] contentWidth \(column.rawValue) empty")
        return minimumAutoFitWidth(for: column)
    }

    // MARK: - Minimum Auto Fit Width
    static func minimumAutoFitWidth(for column: ColumnID) -> CGFloat {
        max(max(column.minWidth, column.minHeaderWidth), ColumnAutoFitMetrics.emptyColumnWidth)
    }

    // MARK: - Text Samples
    /// For large directories, sampling avoids measuring 19k+ strings.
    /// Takes first 200 + every Nth to cover outliers without full enumeration.
    private static let samplingThreshold = 500

    // MARK: - Sample automatic fit candidates
    private static func textSamples(_ column: ColumnID, files: [CustomFile]) -> ([String], NSFont) {
        textsAndFont(for: column, files: sampledFiles(files))
    }

    // MARK: - Measure the same formatted values for manual and automatic fitting
    static func textsAndFont(for column: ColumnID, files: [CustomFile]) -> ([String], NSFont) {
        switch column {
        case .name:
            return (files.map(\.nameStr), .systemFont(ofSize: 14, weight: .light))
        case .size:
            let preferences = UserPreferences.shared.snapshot
            return (files.map { PanelMetadataFormatter.size($0.displaySize, format: preferences.sizeFormat, alwaysKB: preferences.showSizeInKB) }, .monospacedDigitSystemFont(ofSize: 12, weight: .regular))
        case .dateModified:
            let format = UserPreferences.shared.snapshot.dateFormat
            return (files.map { PanelMetadataFormatter.date($0.modifiedDate, format: format) }, .monospacedDigitSystemFont(ofSize: 12, weight: .regular))
        case .kind:
            return (files.map(\.kindFormatted), .systemFont(ofSize: 12))
        case .permissions:
            return (files.map(\.permissionsFormatted), .monospacedSystemFont(ofSize: 11, weight: .regular))
        case .owner:
            return (files.map(\.ownerFormatted), .systemFont(ofSize: 12, weight: .regular))
        case .childCount:
            return (files.map(\.childCountFormatted), .monospacedDigitSystemFont(ofSize: 12, weight: .regular))
        case .dateCreated:
            let format = UserPreferences.shared.snapshot.dateFormat
            return (files.map { PanelMetadataFormatter.date($0.creationDate, format: format) }, .monospacedDigitSystemFont(ofSize: 12, weight: .regular))
        case .dateLastOpened:
            let format = UserPreferences.shared.snapshot.dateFormat
            return (files.map { PanelMetadataFormatter.date($0.lastOpenedDate, format: format) }, .monospacedDigitSystemFont(ofSize: 12, weight: .regular))
        case .dateAdded:
            let format = UserPreferences.shared.snapshot.dateFormat
            return (files.map { PanelMetadataFormatter.date($0.dateAdded, format: format) }, .monospacedDigitSystemFont(ofSize: 12, weight: .regular))
        case .group:
            return (files.map(\.groupNameFormatted), .systemFont(ofSize: 12))
        case .finderVersion:
            return (files.map(\.finderVersion), .systemFont(ofSize: 12))
        case .finderComment:
            return (files.map(\.finderComment), .systemFont(ofSize: 12))
        case .finderTags:
            return (files.map(\.finderTagsFormatted), .systemFont(ofSize: 12))
        }
    }


    // MARK: - Keep the first 200 rows and spread the rest through the final entry
    static func sampleIndices(count: Int) -> [Int] {
        guard count > samplingThreshold else { return Array(0..<count) }
        let head = 200
        let tail = samplingThreshold - head
        return Array(0..<head) + (0..<tail).map { head + $0 * (count - head - 1) / (tail - 1) }
    }

    // MARK: - Flat list samples
    private static func sampledFiles(_ files: [CustomFile]) -> [CustomFile] {
        guard files.count > samplingThreshold else { return files }
        return sampleIndices(count: files.count).map { files[$0] }
    }

    // MARK: - Tree samples preserve the indent of each selected row
    private static func sampledNameSamples(files: [CustomFile], extraWidths: [CGFloat]) -> [(file: CustomFile, extraWidth: CGFloat)] {
        sampleIndices(count: min(files.count, extraWidths.count)).map { (files[$0], extraWidths[$0]) }
    }

    // MARK: - Text width cache
    private struct TextKey: Hashable {
        let font: NSFont
        let text: String
    }
    private static var widthCache: [TextKey: CGFloat] = [:]

    // MARK: - Release cached labels on memory pressure or idle trim
    static func clearCache() {
        widthCache.removeAll()
    }

    // MARK: - Text Widths
    static func measuredTextWidths(_ texts: [String], font: NSFont) -> [CGFloat] {
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        return texts.map { text in
            let key = TextKey(font: font, text: text)
            if let cached = widthCache[key] { return cached }
            let width = (text as NSString).size(withAttributes: attributes).width
            if text.utf8.count <= 256 {
                if widthCache.count >= 2048 { clearCache() }
                widthCache[key] = width
            }
            return width
        }
    }

    // MARK: - Real Content
    private static func isRealContent(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        let stripped = text.trimmingCharacters(in: .whitespaces)
        return !stripped.allSatisfy { character in
            character == "-" || character == "\u{2013}" || character == "\u{2014}" || character == "\u{2015}"
        }
    }

    // MARK: - Clipping Percentile
    private static func clippingSafePercentileWidth(_ measuredWidths: [CGFloat]) -> CGFloat {
        guard !measuredWidths.isEmpty else { return ColumnAutoFitMetrics.emptyColumnWidth }
        let sortedWidths = measuredWidths.sorted()
        let percentileIndex = Int(floor(CGFloat(sortedWidths.count - 1) * (1 - correctiveClippingThreshold)))
        return sortedWidths[max(0, min(percentileIndex, sortedWidths.count - 1))]
    }

    // MARK: - Trimmed Widths
    private static func trimmedWidths(_ widths: [CGFloat], trimFraction: Double) -> [CGFloat] {
        guard widths.count >= 5 else { return widths }
        let sorted = widths.sorted()
        let trimCount = max(1, Int(floor(Double(sorted.count) * trimFraction)))
        let lo = trimCount
        let hi = sorted.count - trimCount
        guard lo < hi else { return widths }
        return Array(sorted[lo..<hi])
    }
}

private extension CGFloat {
    // MARK: - Clamped
    func clamped(to range: ClosedRange<CGFloat>) -> CGFloat {
        Swift.max(range.lowerBound, Swift.min(self, range.upperBound))
    }
}
