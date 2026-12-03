// ThumbnailImageLoader.swift
// MiMiNavigator
//
// Description: Content-based, size-limited image thumbnails for the file grid.

import AppKit
import Darwin
import ImageIO
import Synchronization
import UniformTypeIdentifiers

// MARK: - Thumbnail Image Loader
enum ThumbnailImageLoader {
    private static let readQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "MiMiNavigator.thumbnailReads"
        queue.qualityOfService = .utility
        queue.maxConcurrentOperationCount = 4
        return queue
    }()

    // MARK: - Load Image
    static func image(for url: URL, pixelEdge: Int) async -> NSImage? {
        guard url.isFileURL,
              UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true else { return nil }
        let cancelled = Mutex(false)
        let image: CGImage? = await withTaskCancellationHandler {
            for delay in [Duration.zero, .seconds(1), .seconds(3)] {
                do {
                    if delay != .zero { try await Task.sleep(for: delay) }
                    try Task.checkCancellation()
                } catch {
                    return nil
                }
                let result = await withCheckedContinuation { continuation in
                    readQueue.addOperation {
                        guard !cancelled.withLock({ $0 }) else {
                            continuation.resume(returning: (nil as CGImage?, false))
                            return
                        }
                        continuation.resume(returning: readThumbnail(at: url, pixelEdge: pixelEdge))
                    }
                }
                if let image = result.0 { return image }
                guard result.1 else { return nil }
            }
            return nil
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
        guard !Task.isCancelled, let image else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }

    // MARK: - Coordinate reads of dataless images
    private static func readThumbnail(at url: URL, pixelEdge: Int) -> (CGImage?, retry: Bool) {
        var info = stat()
        guard stat(url.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else { return (nil, false) }
        guard (info.st_flags & UInt32(SF_DATALESS)) != 0 else { return (decode(url, pixelEdge: pixelEdge), false) }
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var error: NSError?
        var image: CGImage?
        coordinator.coordinate(readingItemAt: url, options: [], error: &error) { readableURL in
            image = decode(readableURL, pixelEdge: pixelEdge)
        }
        return (image, image == nil)
    }

    // MARK: - Decode a size-limited thumbnail
    private static func decode(_ url: URL, pixelEdge: Int) -> CGImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, pixelEdge),
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
