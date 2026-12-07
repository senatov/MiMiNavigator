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
        let refresh: @MainActor () async -> Void = { [weak appState] in
            guard let appState else { return }
            await Self.refresh(panel, appState: appState)
        }
        isRunning = true
        Task {
            defer { isRunning = false }
            var changes: [PhotoMetadataChange] = []
            var results: [URL: [String]] = [:]
            var hadErrors = false
            var photoLocations: [(URL, CLLocationCoordinate2D, String)] = []
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "dd.MM.yyyy"
            for url in urls {
                guard let metadata = await ThumbnailMetadata.load(from: url, knownCreationDate: nil, allowCloudDownload: true),
                      let date = metadata.photoDate else {
                    results[url, default: []].append("No readable capture date")
                    continue
                }
                do {
                    if let change = try PhotoMetadataChange.applyFileDates(date, to: url) {
                        changes.append(change)
                        results[url, default: []].append("Created and Modified set from EXIF")
                    } else {
                        results[url, default: []].append("Both dates already matched")
                    }
                } catch {
                    hadErrors = true
                    results[url, default: []].append("File dates: \(error.localizedDescription)")
                }
                if let coordinate = metadata.location {
                    formatter.timeZone = metadata.photoTimeZone
                    photoLocations.append((url, coordinate, formatter.string(from: date)))
                }
            }
            if !changes.isEmpty { await refresh() }
            var places: [String: String] = [:]
            for (url, coordinate, date) in photoLocations {
                do {
                    let place = try await Self.place(at: coordinate, cache: &places)
                    if let change = try PhotoMetadataChange.appendComment("\(place) · \(date)", to: url) {
                        changes.append(change)
                        results[url, default: []].append("Finder comment added")
                    } else {
                        results[url, default: []].append("Finder comment already matched")
                    }
                } catch {
                    hadErrors = true
                    results[url, default: []].append("Finder comment: \(error.localizedDescription)")
                }
            }
            let lines = urls.map { url in
                "\(url.lastPathComponent) — \(results[url, default: []].joined(separator: " · "))"
            }
            for line in lines { log.info("[PhotoMetadata] \(line)") }
            let details = lines.joined(separator: "\n")
            let undo = PhotoMetadataChange.undo(changes, refresh: refresh)
            if hadErrors {
                FileOperationOutcomePresenter.failure(.photoMetadata, message: details, undo: undo)
            } else if changes.isEmpty {
                InAppNoticeCenter.shared.showToast("No photo metadata changes", message: details)
            } else {
                FileOperationOutcomePresenter.success(.photoMetadata, itemCount: Set(changes.map(\.url)).count, detailMessage: details, undo: undo)
            }
        }
    }

    // MARK: - Refresh file dates in the panel
    private static func refresh(_ panel: FavPanelSide, appState: AppState) async {
        await appState.scanner.clearCooldown(for: panel)
        await appState.refreshFiles(for: panel, force: true)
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

    // MARK: - Update error
    private enum UpdateError: LocalizedError {
        case placeUnavailable

        var errorDescription: String? { "No geographic name is available for the photo coordinates" }
    }
}
