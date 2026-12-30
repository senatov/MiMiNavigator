// SystemIconNormalizer.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: Crops transparent system-icon padding and produces a Retina-ready row icon.

import AppKit

// MARK: - System Icon Normalizer
enum SystemIconNormalizer {
    static let logicalSize = NSSize(width: 18, height: 18)
    private static let alphaThreshold: UInt8 = 20
    // MARK: - Normalize
    @MainActor
    static func normalize(_ image: NSImage, size: NSSize = logicalSize, displayScale: CGFloat? = nil) -> NSImage {
        let scale = displayScale ?? NSScreen.main?.backingScaleFactor ?? 2
        let pixelDimension = max(1, Int((max(size.width, size.height) * scale).rounded()))
        guard let source = sourceImage(from: image, pixels: pixelDimension),
              let sourceContext = bitmapContext(pixelDimension: pixelDimension),
              let sourceData = sourceContext.data
        else { return sizedCopy(of: image, size: size) }
        drawAspectFit(source, in: sourceContext, pixelDimension: pixelDimension)
        let bytes = sourceData.bindMemory(to: UInt8.self, capacity: pixelDimension * pixelDimension * 4)
        guard let bounds = alphaBounds(bytes: bytes, pixelDimension: pixelDimension) else { return sizedCopy(of: image, size: size) }
        guard let cropped = sourceContext.makeImage()?.cropping(to: bounds),
              let outputContext = bitmapContext(pixelDimension: pixelDimension)
        else { return sizedCopy(of: image, size: size) }
        outputContext.interpolationQuality = .high
        outputContext.draw(cropped, in: fittedDestinationRect(for: bounds, pixelDimension: pixelDimension))
        guard let output = outputContext.makeImage() else { return sizedCopy(of: image, size: size) }
        let representation = NSBitmapImageRep(cgImage: output)
        representation.size = size
        let result = NSImage(size: size)
        result.addRepresentation(representation)
        return result
    }
    // MARK: - Source Image
    static func sourceImage(from image: NSImage, pixels: Int) -> CGImage? {
        let bitmaps = image.representations.compactMap { $0 as? NSBitmapImageRep }
        if let source = bitmaps.filter({ max($0.pixelsWide, $0.pixelsHigh) >= pixels })
            .min(by: { max($0.pixelsWide, $0.pixelsHigh) < max($1.pixelsWide, $1.pixelsHigh) })?.cgImage {
            return source
        }
        var proposedRect = NSRect(x: 0, y: 0, width: pixels, height: pixels)
        return image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil)
    }
    // MARK: - Bitmap Context
    static func bitmapContext(pixelDimension: Int) -> CGContext? {
        CGContext(
            data: nil,
            width: pixelDimension,
            height: pixelDimension,
            bitsPerComponent: 8,
            bytesPerRow: pixelDimension * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    }
    // MARK: - Initial Draw
    private static func drawAspectFit(_ image: CGImage, in context: CGContext, pixelDimension: Int) {
        let scale = min(
            CGFloat(pixelDimension) / CGFloat(image.width),
            CGFloat(pixelDimension) / CGFloat(image.height)
        )
        let width = CGFloat(image.width) * scale
        let height = CGFloat(image.height) * scale
        let rect = CGRect(
            x: (CGFloat(pixelDimension) - width) / 2,
            y: (CGFloat(pixelDimension) - height) / 2,
            width: width,
            height: height
        )
        context.interpolationQuality = .high
        context.draw(image, in: rect)
    }
    // MARK: - Alpha Bounds
    private static func alphaBounds(bytes: UnsafePointer<UInt8>, pixelDimension: Int) -> CGRect? {
        var minX = pixelDimension
        var minY = pixelDimension
        var maxX = -1
        var maxY = -1
        for y in 0..<pixelDimension {
            for x in 0..<pixelDimension where bytes[(y * pixelDimension + x) * 4 + 3] > alphaThreshold {
                minX = min(minX, x)
                minY = min(minY, y)
                maxX = max(maxX, x)
                maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }
    // MARK: - Destination Geometry
    /// Centers the cropped artwork 1:1 in the canvas. Any resample at row-icon
    /// sizes visibly softens edges on 1x displays, so only shrink when the crop
    /// defensively exceeds the canvas (it cannot after alphaBounds, but stay safe).
    static func fittedDestinationRect(for sourceBounds: CGRect, pixelDimension: Int = 36) -> CGRect {
        let scale = min(
            1.0,
            CGFloat(pixelDimension) / max(sourceBounds.width, 1),
            CGFloat(pixelDimension) / max(sourceBounds.height, 1)
        )
        let width = (sourceBounds.width * scale).rounded()
        let height = (sourceBounds.height * scale).rounded()
        return CGRect(
            x: ((CGFloat(pixelDimension) - width) / 2).rounded(),
            y: ((CGFloat(pixelDimension) - height) / 2).rounded(),
            width: width,
            height: height
        )
    }
    // MARK: - Fallback
    @MainActor
    private static func sizedCopy(of image: NSImage, size: NSSize) -> NSImage {
        let copy = image.copy() as? NSImage ?? image
        copy.size = size
        return copy
    }
}
