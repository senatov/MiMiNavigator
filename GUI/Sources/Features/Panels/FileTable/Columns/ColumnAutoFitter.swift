// ColumnAutoFitter.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.

import FileModelKit
import Foundation

// MARK: - Column Auto Fitter
@MainActor
enum ColumnAutoFitter {
    private static let widthStabilityEpsilon: CGFloat = 1

    // MARK: - Auto Fit All
    static func autoFitAll(layout: ColumnLayoutModel, files: [CustomFile], nameExtraWidths: [CGFloat] = []) {
        let activity = DiagnosticActivity.shared.begin("autofit:\(files.count)")
        let started = Date()
        var outcome = "no-result"
        defer {
            DiagnosticActivity.shared.end(activity, outcome: outcome)
            let elapsed = Date().timeIntervalSince(started)
            if elapsed >= 0.05 {
                log.warning("[AutoFit] slow measurement files=\(files.count) columns=\(layout.fixedColumns.count) outcome=\(outcome) elapsed=\(String(format: "%.3f", elapsed))s")
            }
        }
        log.verbose("[AutoFit] autoFitAll start container=\(ColumnAutoFitLayout.pt(layout.containerWidth)) files=\(files.count) fixedCols=\(layout.fixedColumns.count)")
        guard let result = makeAutoFitResult(layout: layout, files: files, nameExtraWidths: nameExtraWidths) else {
            log.verbose("[AutoFit] autoFitAll skip no result")
            return
        }
        guard needsUpdate(layout: layout, result: result) else {
            outcome = "stable"
            log.verbose("[AutoFit] autoFitAll skip widths stable")
            return
        }
        let colSummary = result.fixedColumns.map { "\($0.id.rawValue)=\(ColumnAutoFitLayout.pt($0.width))" }.joined(separator: " ")
        log.info("[AutoFit] APPLY name=\(ColumnAutoFitLayout.pt(result.nameWidth)) \(colSummary)")
        apply(result: result, to: layout)
        outcome = "applied"
    }

    // MARK: - Result
    private static func makeAutoFitResult(layout: ColumnLayoutModel, files: [CustomFile], nameExtraWidths: [CGFloat]) -> ColumnAutoFitResult? {
        guard layout.containerWidth > 0, !files.isEmpty else { return nil }
        let measurements = layout.fixedColumns.map { ($0.id, ColumnAutoFitMeasurer.measure($0.id, files: files)) }
        let correct = measurements.contains { $0.1.needsCorrection }
        let fixedColumns = measurements.map { id, measurement in
            FittedColumn(id: id, width: correct ? measurement.corrected : measurement.width)
        }
        let nameWidth = ColumnAutoFitMeasurer.contentWidth(for: .name, files: files, nameExtraWidths: nameExtraWidths)
        let finalNameWidth = ColumnAutoFitLayout.nameWidth(
            calculatedNameWidth: nameWidth,
            containerWidth: layout.containerWidth,
            fixedColumns: fixedColumns
        )
        return ColumnAutoFitResult(fixedColumns: fixedColumns, nameWidth: finalNameWidth)
    }

    // MARK: - Needs Update
    private static func needsUpdate(layout: ColumnLayoutModel, result: ColumnAutoFitResult) -> Bool {
        let nameDelta = abs(layout.nameWidth - result.nameWidth)
        let isNameStable = nameDelta < widthStabilityEpsilon
        let areFixedColumnsStable = result.fixedColumns.allSatisfy { fittedColumn in
            guard let index = layout.columns.firstIndex(where: { $0.id == fittedColumn.id }) else { return true }
            return abs(layout.columns[index].width - fittedColumn.width) < widthStabilityEpsilon
        }
        return !isNameStable || !areFixedColumnsStable
    }

    // MARK: - Apply
    private static func apply(result: ColumnAutoFitResult, to layout: ColumnLayoutModel) {
        let widths = Dictionary(uniqueKeysWithValues: result.fixedColumns.map { ($0.id, $0.width) })
        layout.applyAutoFitWidths(widths, nameWidth: result.nameWidth)
    }
}
