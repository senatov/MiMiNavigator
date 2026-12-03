import CoreLocation
import Darwin
import Foundation
import ImageIO
import Synchronization
import UniformTypeIdentifiers

// MARK: - Thumbnail metadata
struct ThumbnailMetadata: Sendable {
    let creationDate: Date?
    let photoDate: Date?
    let mapURL: URL?

    private static let readQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "MiMiNavigator.thumbnailMetadata"
        queue.qualityOfService = .utility
        queue.maxConcurrentOperationCount = 2
        return queue
    }()

    // MARK: - Load optional metadata after the preview
    static func load(from url: URL, knownCreationDate: Date?) async -> Self? {
        guard url.isFileURL, !Task.isCancelled else { return nil }
        let cancelled = Mutex(false)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                readQueue.addOperation {
                    guard !cancelled.withLock({ $0 }) else {
                        continuation.resume(returning: nil)
                        return
                    }
                    continuation.resume(returning: read(from: url, knownCreationDate: knownCreationDate))
                }
            }
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
    }

    // MARK: - Read available metadata without requesting cloud content
    private static func read(from url: URL, knownCreationDate: Date?) -> Self {
        let creationDate = knownCreationDate ?? (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate
        var info = stat()
        guard UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true,
              stat(url.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
              (info.st_flags & UInt32(SF_DATALESS)) == 0,
              let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), nil)
                  as? [CFString: Any] else {
            return Self(creationDate: creationDate, photoDate: nil, mapURL: nil)
        }
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let gps = properties[kCGImagePropertyGPSDictionary] as? [CFString: Any]
        return Self(creationDate: creationDate, photoDate: exif.flatMap(photoDate(from:)), mapURL: gps.flatMap(mapURL(from:)))
    }

    // MARK: - Read the original or digitized EXIF date
    private static func photoDate(from exif: [CFString: Any]) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        for key in [kCGImagePropertyExifDateTimeOriginal, kCGImagePropertyExifDateTimeDigitized] {
            if let value = exif[key] as? String, let date = formatter.date(from: value) { return date }
        }
        return nil
    }

    // MARK: - Apply hemisphere references and validate coordinates
    private static func mapURL(from gps: [CFString: Any]) -> URL? {
        guard let latitudeValue = gps[kCGImagePropertyGPSLatitude] as? NSNumber,
              let longitudeValue = gps[kCGImagePropertyGPSLongitude] as? NSNumber else { return nil }
        let rawLatitude = latitudeValue.doubleValue
        let rawLongitude = longitudeValue.doubleValue
        let latitude = (gps[kCGImagePropertyGPSLatitudeRef] as? String)?.uppercased() == "S" ? -abs(rawLatitude) : rawLatitude
        let longitude = (gps[kCGImagePropertyGPSLongitudeRef] as? String)?.uppercased() == "W" ? -abs(rawLongitude) : rawLongitude
        guard CLLocationCoordinate2DIsValid(CLLocationCoordinate2D(latitude: latitude, longitude: longitude)) else { return nil }
        return URL(string: "https://maps.apple.com/?ll=\(latitude),\(longitude)")
    }
}
