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
    let photoTimeZone: TimeZone?
    let location: CLLocationCoordinate2D?

    private static let readQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "MiMiNavigator.thumbnailMetadata"
        queue.qualityOfService = .utility
        queue.maxConcurrentOperationCount = 2
        return queue
    }()

    // MARK: - Load optional metadata after the preview
    static func load(from url: URL, knownCreationDate: Date?, allowCloudDownload: Bool = false) async -> Self? {
        guard url.isFileURL, !Task.isCancelled else { return nil }
        let cancelled = Mutex(false)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                readQueue.addOperation {
                    guard !cancelled.withLock({ $0 }) else {
                        continuation.resume(returning: nil)
                        return
                    }
                    continuation.resume(returning: read(from: url, knownCreationDate: knownCreationDate, allowCloudDownload: allowCloudDownload))
                }
            }
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
    }

    // MARK: - Read image metadata
    private static func read(from url: URL, knownCreationDate: Date?, allowCloudDownload: Bool) -> Self {
        let creationDate = knownCreationDate ?? (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate
        var info = stat()
        guard UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true,
              stat(url.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
              allowCloudDownload || (info.st_flags & UInt32(SF_DATALESS)) == 0,
              let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), nil)
                  as? [CFString: Any] else {
            return Self(creationDate: creationDate, photoDate: nil, photoTimeZone: nil, location: nil)
        }
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let gps = properties[kCGImagePropertyGPSDictionary] as? [CFString: Any]
        let capture = exif.flatMap(photoDate(from:))
        return Self(creationDate: creationDate, photoDate: capture?.date, photoTimeZone: capture?.timeZone, location: gps.flatMap(location(from:)))
    }

    // MARK: - Read the original or digitized EXIF date
    private static func photoDate(from exif: [CFString: Any]) -> (date: Date, timeZone: TimeZone)? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        let keys = [
            (kCGImagePropertyExifDateTimeOriginal, kCGImagePropertyExifOffsetTimeOriginal),
            (kCGImagePropertyExifDateTimeDigitized, kCGImagePropertyExifOffsetTimeDigitized)
        ]
        for (dateKey, offsetKey) in keys {
            let timeZone = (exif[offsetKey] as? String).flatMap { TimeZone(identifier: "GMT" + $0) } ?? .current
            formatter.timeZone = timeZone
            if let value = exif[dateKey] as? String, let date = formatter.date(from: value) {
                return (date, timeZone)
            }
        }
        return nil
    }

    // MARK: - Apply hemisphere references and validate coordinates
    private static func location(from gps: [CFString: Any]) -> CLLocationCoordinate2D? {
        guard let latitudeValue = gps[kCGImagePropertyGPSLatitude] as? NSNumber,
              let longitudeValue = gps[kCGImagePropertyGPSLongitude] as? NSNumber else { return nil }
        let rawLatitude = latitudeValue.doubleValue
        let rawLongitude = longitudeValue.doubleValue
        let latitude = (gps[kCGImagePropertyGPSLatitudeRef] as? String)?.uppercased() == "S" ? -abs(rawLatitude) : rawLatitude
        let longitude = (gps[kCGImagePropertyGPSLongitudeRef] as? String)?.uppercased() == "W" ? -abs(rawLongitude) : rawLongitude
        let location = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        return CLLocationCoordinate2DIsValid(location) ? location : nil
    }
}
