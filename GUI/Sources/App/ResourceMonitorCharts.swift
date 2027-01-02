// ResourceMonitorCharts.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Compact engineering-style charts for live application resources.

import SwiftUI

// MARK: - Resource Chart Scale
struct ResourceChartScale {
    static let capacity = 24

    // MARK: - Memory Ceiling
    static func memoryCeiling(_ values: [MemoryGraphSample]) -> Double {
        let peak = values.map(\.footprint).max() ?? 0
        return max(32, ceil(peak * 1.15 / 16) * 16)
    }

    // MARK: - Thread Bounds
    static func threadBounds(_ values: [Double]) -> ClosedRange<Double> {
        let low = values.min() ?? 0
        let high = values.max() ?? 0
        return max(0, floor(low - 3))...max(6, ceil(high + 3))
    }

    // MARK: - Plot Point
    static func point(index: Int, count: Int, value: Double, bounds: ClosedRange<Double>, size: CGSize) -> CGPoint {
        let width = max(size.width - 6, 1)
        let height = max(size.height - 6, 1)
        let x = 3 + width * CGFloat(capacity - count + index) / CGFloat(capacity - 1)
        let fraction = min(max((value - bounds.lowerBound) / max(bounds.upperBound - bounds.lowerBound, 1), 0), 1)
        return CGPoint(x: x, y: 3 + height * CGFloat(1 - fraction))
    }

    // MARK: - Dynamic Zoom Scale
    static let minimumFillFraction: CGFloat = 2.0 / 3.0
    static let minimumZoom: CGFloat = 2
    static let typicalMaximumZoom: CGFloat = 3

    static func zoomScale(span: CGFloat, plotSpan: CGFloat) -> CGFloat {
        guard span > 0, plotSpan > 0 else { return 1 }
        let minimumSpan = plotSpan * minimumFillFraction
        let fillScale = minimumSpan / span
        let typicalScale = min(typicalMaximumZoom, max(minimumZoom, fillScale))
        let requiredScale = max(typicalScale, fillScale)
        // Fit dense histories instead of pinning outer samples to the plot edges.
        return min(requiredScale, plotSpan / span)
    }

    // MARK: - Centered Zoom
    static func zoomedPoints(_ points: [CGPoint], size: CGSize, reference: [CGPoint]? = nil) -> [CGPoint] {
        let referencePoints = reference ?? points
        guard !referencePoints.isEmpty else { return points }
        let xs = referencePoints.map(\.x)
        let ys = referencePoints.map(\.y)
        let minX = xs.min() ?? 0
        let maxX = xs.max() ?? 0
        let minY = ys.min() ?? 0
        let maxY = ys.max() ?? 0
        let plotWidth = max(size.width - 6, 1)
        let plotHeight = max(size.height - 6, 1)
        let sourceCenter = CGPoint(x: (minX + maxX) / 2, y: (minY + maxY) / 2)
        let targetCenter = CGPoint(x: 3 + plotWidth / 2, y: 3 + plotHeight / 2)
        let xScale = zoomScale(span: maxX - minX, plotSpan: plotWidth)
        let yScale = zoomScale(span: maxY - minY, plotSpan: plotHeight)
        return points.map { point in
            let x = targetCenter.x + (point.x - sourceCenter.x) * xScale
            let y = targetCenter.y + (point.y - sourceCenter.y) * yScale
            return CGPoint(x: x, y: y)
        }
    }

    // MARK: - Shared Memory Zoom
    static func zoomedMemoryPoints(total: [CGPoint], active: [CGPoint], size: CGSize) -> (total: [CGPoint], active: [CGPoint]) {
        let reference = total + active
        return (
            zoomedPoints(total, size: size, reference: reference),
            zoomedPoints(active, size: size, reference: reference)
        )
    }
}

// MARK: - Resource Chart Drawing
enum ResourceChartDrawing {
    static let footprint = Color(#colorLiteral(red: 0.10, green: 0.52, blue: 0.78, alpha: 1))
    static let compressed = Color(#colorLiteral(red: 0.94, green: 0.73, blue: 0.12, alpha: 1))
    static let delayed = Color(#colorLiteral(red: 0.86, green: 0.18, blue: 0.23, alpha: 1))
    static let threads = Color(#colorLiteral(red: 0.37, green: 0.35, blue: 0.86, alpha: 1))

    // MARK: - Line
    static func line(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for point in points.dropFirst() { path.addLine(to: point) }
        return path
    }

    // MARK: - Solid bar
    static func bar(_ context: GraphicsContext, top: CGPoint, bottom: CGFloat, size: CGSize, color: Color) {
        let width = max(1, (size.width - 6) / CGFloat(ResourceChartScale.capacity) * 0.58)
        let height = bottom - top.y
        guard height > 0 else { return }
        let rect = CGRect(x: top.x - width / 2, y: top.y, width: width, height: height)
        let path = RoundedRectangle(cornerRadius: min(width / 2, 1.25), style: .continuous).path(in: rect)
        context.fill(path, with: .color(color))
    }
}

// MARK: - Memory Resource Chart
struct MemoryResourceChart: View {
    let samples: [MemoryGraphSample]
    let tint: Color
    let lineTint: Color

    // MARK: - Body
    var body: some View {
        Canvas { context, size in
            guard !samples.isEmpty else { return }
            context.clip(to: Path(CGRect(x: 3, y: 3, width: max(size.width - 6, 1), height: max(size.height - 6, 1))))
            let bounds = 0...ResourceChartScale.memoryCeiling(samples)
            let total = samples.enumerated().map { ResourceChartScale.point(index: $0.offset, count: samples.count, value: $0.element.footprint, bounds: bounds, size: size) }
            let active = samples.enumerated().map { ResourceChartScale.point(index: $0.offset, count: samples.count, value: $0.element.uncompressed, bounds: bounds, size: size) }
            let zoomed = ResourceChartScale.zoomedMemoryPoints(total: total, active: active, size: size)
            for index in samples.indices {
                ResourceChartDrawing.bar(context, top: zoomed.active[index], bottom: size.height - 3, size: size, color: tint)
                if samples[index].compressed > 0 {
                    ResourceChartDrawing.bar(context, top: zoomed.total[index], bottom: zoomed.active[index].y, size: size, color: ResourceChartDrawing.compressed)
                }
            }
            context.stroke(ResourceChartDrawing.line(zoomed.total), with: .color(lineTint), style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round))
        }
    }
}

// MARK: - Thread Resource Chart
struct ThreadResourceChart: View {
    let samples: [ThreadGraphSample]
    let tint: Color
    let lineTint: Color

    // MARK: - Body
    var body: some View {
        Canvas { context, size in
            context.clip(to: Path(CGRect(x: 3, y: 3, width: max(size.width - 6, 1), height: max(size.height - 6, 1))))
            let bounds = ResourceChartScale.threadBounds(samples.map(\.count))
            let points = samples.enumerated().map {
                ResourceChartScale.point(index: $0.offset, count: samples.count, value: $0.element.count, bounds: bounds, size: size)
            }
            let zoomedPoints = ResourceChartScale.zoomedPoints(points, size: size)
            for (sample, point) in zip(samples, zoomedPoints) {
                let color = sample.wasDelayed ? ResourceChartDrawing.delayed : tint
                ResourceChartDrawing.bar(context, top: point, bottom: size.height - 3, size: size, color: color)
            }
            context.stroke(ResourceChartDrawing.line(zoomedPoints), with: .color(lineTint), style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round))
        }
    }
}
