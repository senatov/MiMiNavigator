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
}

// MARK: - Resource Chart Drawing
enum ResourceChartDrawing {
    static let footprint = Color(#colorLiteral(red: 0.10, green: 0.52, blue: 0.78, alpha: 1))
    static let compressed = Color(#colorLiteral(red: 0.94, green: 0.73, blue: 0.12, alpha: 1))
    static let delayed = Color(#colorLiteral(red: 0.86, green: 0.18, blue: 0.23, alpha: 1))
    static let threads = Color(#colorLiteral(red: 0.37, green: 0.35, blue: 0.86, alpha: 1))

    // MARK: - Grid
    static func grid(_ context: GraphicsContext, size: CGSize) {
        var path = Path()
        for fraction in [CGFloat(0), 0.25, 0.5, 0.75, 1] {
            let y = 3 + (size.height - 6) * fraction
            path.move(to: CGPoint(x: 3, y: y))
            path.addLine(to: CGPoint(x: size.width - 3, y: y))
        }
        for fraction in [CGFloat(0.25), CGFloat(0.5), CGFloat(0.75)] {
            let x = 3 + (size.width - 6) * fraction
            path.move(to: CGPoint(x: x, y: 3))
            path.addLine(to: CGPoint(x: x, y: size.height - 3))
        }
        context.stroke(path, with: .color(Color.primary.opacity(0.075)), lineWidth: 0.5)
    }

    // MARK: - Line
    static func line(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for point in points.dropFirst() { path.addLine(to: point) }
        return path
    }

    // MARK: - Gradient bar
    static func bar(_ context: GraphicsContext, top: CGPoint, bottom: CGFloat, size: CGSize, color: Color, emphasized: Bool = false) {
        let width = max(1, (size.width - 6) / CGFloat(ResourceChartScale.capacity) * 0.76)
        let height = bottom - top.y
        guard height > 0 else { return }
        let rect = CGRect(x: top.x - width / 2, y: top.y, width: width, height: height)
        context.fill(Path(rect), with: .linearGradient(
            Gradient(colors: [color.opacity(emphasized ? 0.67 : 0.39), color.opacity(emphasized ? 0.26 : 0.10)]),
            startPoint: CGPoint(x: top.x, y: top.y),
            endPoint: CGPoint(x: top.x, y: bottom)
        ))
    }

    // MARK: - Current Marker
    static func marker(_ context: GraphicsContext, point: CGPoint, color: Color) {
        let circle = Path(ellipseIn: CGRect(x: point.x - 1.5, y: point.y - 1.5, width: 3, height: 3))
        context.fill(circle, with: .color(color))
        context.stroke(circle, with: .color(Color(nsColor: .windowBackgroundColor)), lineWidth: 0.75)
    }
}

// MARK: - Resource Chart Frame
struct ResourceChartFrameStyle: ViewModifier {

    // MARK: - Body
    func body(content: Content) -> some View {
        content
            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 4))
            .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(Color.primary.opacity(0.13), lineWidth: 0.5) }
            .clipShape(RoundedRectangle(cornerRadius: 4))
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
            ResourceChartDrawing.grid(context, size: size)
            guard !samples.isEmpty else { return }
            let bounds = 0...ResourceChartScale.memoryCeiling(samples)
            let total = samples.enumerated().map { ResourceChartScale.point(index: $0.offset, count: samples.count, value: $0.element.footprint, bounds: bounds, size: size) }
            let active = samples.enumerated().map { ResourceChartScale.point(index: $0.offset, count: samples.count, value: $0.element.uncompressed, bounds: bounds, size: size) }
            for index in samples.indices {
                ResourceChartDrawing.bar(context, top: active[index], bottom: size.height - 3, size: size, color: tint)
                if samples[index].compressed > 0 {
                    ResourceChartDrawing.bar(context, top: total[index], bottom: active[index].y, size: size, color: ResourceChartDrawing.compressed, emphasized: true)
                }
            }
            context.stroke(ResourceChartDrawing.line(total), with: .color(lineTint), style: StrokeStyle(lineWidth: 0.95, lineCap: .round, lineJoin: .round))
            if let last = total.last { ResourceChartDrawing.marker(context, point: last, color: lineTint) }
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
            ResourceChartDrawing.grid(context, size: size)
            let bounds = ResourceChartScale.threadBounds(samples.map(\.count))
            let points = samples.enumerated().map {
                ResourceChartScale.point(index: $0.offset, count: samples.count, value: $0.element.count, bounds: bounds, size: size)
            }
            for (sample, point) in zip(samples, points) {
                let color = sample.wasDelayed ? ResourceChartDrawing.delayed : tint
                ResourceChartDrawing.bar(context, top: point, bottom: size.height - 3, size: size, color: color, emphasized: sample.wasDelayed)
                if sample.wasDelayed { ResourceChartDrawing.marker(context, point: point, color: color) }
            }
            context.stroke(ResourceChartDrawing.line(points), with: .color(lineTint), style: StrokeStyle(lineWidth: 0.95, lineCap: .round, lineJoin: .round))
            if let last = points.last {
                let color = samples.last?.wasDelayed == true ? ResourceChartDrawing.delayed : lineTint
                ResourceChartDrawing.marker(context, point: last, color: color)
            }
        }
    }
}
