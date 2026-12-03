import CoreLocation
import Foundation

// MARK: - Photo Map Provider
enum PhotoMapProvider: String, CaseIterable {
    case appleMaps
    case googleMaps
    case openStreetMap

    var title: String {
        switch self {
        case .appleMaps: "Apple Maps"
        case .googleMaps: "Google Maps"
        case .openStreetMap: "OpenStreetMap"
        }
    }

    // MARK: - Location link
    func url(for location: CLLocationCoordinate2D) -> URL? {
        guard CLLocationCoordinate2DIsValid(location) else { return nil }
        let latitude = location.latitude
        let longitude = location.longitude
        switch self {
        case .appleMaps:
            return URL(string: "https://maps.apple.com/?ll=\(latitude),\(longitude)")
        case .googleMaps:
            return URL(string: "https://www.google.com/maps/search/?api=1&query=\(latitude)%2C\(longitude)")
        case .openStreetMap:
            return URL(string: "https://www.openstreetmap.org/?mlat=\(latitude)&mlon=\(longitude)#map=15/\(latitude)/\(longitude)")
        }
    }
}
