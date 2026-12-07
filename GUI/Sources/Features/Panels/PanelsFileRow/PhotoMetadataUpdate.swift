import AppKit
import FileModelKit
import MapKit
import Observation
import UniformTypeIdentifiers

// MARK: - Photo metadata update
@MainActor
@Observable
final class PhotoMetadataUpdate {
    static let shared = PhotoMetadataUpdate()
    private(set) var isRunning = false

    // MARK: - Identify local image files
    static func supports(_ file: CustomFile) -> Bool {
        !file.isDirectory && !file.isSymbolicDirectory && !file.isParentEntry && file.urlValue.isFileURL
            && UTType(filenameExtension: file.urlValue.pathExtension)?.conforms(to: .image) == true
    }

    // MARK: - Apply metadata to the context menu selection
    func apply(to files: [CustomFile], on panel: FavPanelSide, appState: AppState) {
        let urls = files.filter(Self.supports).map(\.urlValue)
        guard !isRunning, !urls.isEmpty else { return }
        log.info("[PhotoMetadata] Starting update for \(urls.count) image(s) on \(panel)")
        isRunning = true
        Task {
            defer { isRunning = false }
            var dated = 0
            var alreadyDated = 0
            var commented = 0
            var dateFailures = 0
            var commentFailures = 0
            var withoutDate = 0
            var photoLocations: [(URL, CLLocationCoordinate2D, String)] = []
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "dd.MM.yyyy"
            for url in urls {
                guard let metadata = await ThumbnailMetadata.load(from: url, knownCreationDate: nil, allowCloudDownload: true),
                      let date = metadata.photoDate else {
                    withoutDate += 1
                    log.debug("[PhotoMetadata] No readable capture date for \(url.lastPathComponent)")
                    continue
                }
                do {
                    if try Self.applyFileDates(date, to: url) {
                        dated += 1
                    } else {
                        alreadyDated += 1
                    }
                } catch {
                    dateFailures += 1
                    log.warning("[PhotoMetadata] File dates for \(url.lastPathComponent): \(error.localizedDescription)")
                }
                if let coordinate = metadata.location {
                    formatter.timeZone = metadata.photoTimeZone
                    photoLocations.append((url, coordinate, formatter.string(from: date)))
                }
            }
            if dated > 0 {
                await appState.scanner.clearCooldown(for: panel)
                await appState.refreshFiles(for: panel, force: true)
            }
            log.info("[PhotoMetadata] Dates updated=\(dated), already matched=\(alreadyDated), missing=\(withoutDate), failures=\(dateFailures), photos with GPS=\(photoLocations.count)")
            var places: [String: String] = [:]
            for (url, coordinate, date) in photoLocations {
                do {
                    let place = try await Self.place(at: coordinate, cache: &places)
                    if try Self.appendComment("\(place) · \(date)", to: url) {
                        commented += 1
                    }
                } catch {
                    commentFailures += 1
                    log.warning("[PhotoMetadata] Finder comment for \(url.lastPathComponent): \(error.localizedDescription)")
                }
            }
            log.info("[PhotoMetadata] Comments added=\(commented), failures=\(commentFailures)")
            InAppNoticeCenter.shared.showToast(
                "Photos with updated file dates: \(dated) · Both dates already matched: \(alreadyDated) · Comments added: \(commented) · No capture date: \(withoutDate) · Errors: \(dateFailures + commentFailures)"
            )
        }
    }

    // MARK: - Set both filesystem dates to the capture time
    private static func applyFileDates(_ date: Date, to url: URL) throws -> Bool {
        let fileManager = FileManager.default
        let attributes = try fileManager.attributesOfItem(atPath: url.path)
        guard attributes[.creationDate] as? Date != date || attributes[.modificationDate] as? Date != date else { return false }
        try fileManager.setAttributes([.creationDate: date, .modificationDate: date], ofItemAtPath: url.path)
        return true
    }

    // MARK: - Resolve the city and country in English
    private static func place(at coordinate: CLLocationCoordinate2D, cache: inout [String: String]) async throws -> String {
        let key = "\(coordinate.latitude),\(coordinate.longitude)"
        if let place = cache[key] { return place }
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        guard let request = MKReverseGeocodingRequest(location: location) else { throw UpdateError.placeUnavailable }
        request.preferredLocale = Locale(identifier: "en_US")
        let items = try await request.mapItems
        guard let address = items.first?.addressRepresentations,
              let country = address.regionName else { throw UpdateError.placeUnavailable }
        let place = [country, address.cityName].compactMap { $0 }.joined(separator: ", ")
        cache[key] = place
        return place
    }

    // MARK: - Append a line through Finder so Get Info displays it
    private static func appendComment(_ line: String, to url: URL) throws -> Bool {
        let script = """
        set photo to (POSIX file \(url.path.appleScriptQuoted)) as alias
        set newLine to \(line.appleScriptQuoted)
        tell application id "com.apple.finder"
            set oldComment to comment of photo
            if oldComment is missing value or oldComment is "" then
                set comment of photo to newLine
            else
                if paragraphs of oldComment contains newLine then return false
                set comment of photo to oldComment & linefeed & newLine
            end if
        end tell
        return true
        """
        var error: NSDictionary?
        guard let result = NSAppleScript(source: script)?.executeAndReturnError(&error), error == nil else {
            throw UpdateError.finder(error?[NSAppleScript.errorMessage] as? String ?? "Finder comment is unavailable")
        }
        return result.booleanValue
    }

    // MARK: - Update error
    private enum UpdateError: LocalizedError {
        case placeUnavailable
        case finder(String)

        var errorDescription: String? {
            switch self {
            case .placeUnavailable: "No geographic name is available for the photo coordinates"
            case .finder(let message): message
            }
        }
    }
}
