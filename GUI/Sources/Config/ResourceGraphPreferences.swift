import Foundation

// MARK: - Resource graph appearance
struct ResourceGraphPreferences: Codable, Sendable {
    var valueSize: Double?
    var captionSize: Double?
    var valueColorHex: String?
    var captionColorHex: String?
    var lineColorHex: String?

    static let intervals = (1...24).map { Double($0) / 2 }
    static let valueSizes = Array(18...30).map(Double.init)
    static let captionSizes = Array(8...13).map(Double.init)

    // MARK: - Normalize old preference values to the available intervals
    static func samplingInterval(_ value: Double) -> Double {
        min(max((value * 2).rounded() / 2, 0.5), 12)
    }
}
