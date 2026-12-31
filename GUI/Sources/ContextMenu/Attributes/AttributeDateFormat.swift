import Foundation

// MARK: - Attribute Date Format
enum AttributeDateFormat {
    static let pattern = "dd.MM.yyyy HH:mm:ss"

    // MARK: - Formatter
    static func formatter(timeZone: TimeZone = .current) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.isLenient = false
        formatter.dateFormat = pattern
        return formatter
    }

    // MARK: - Format
    static func string(from date: Date, timeZone: TimeZone = .current) -> String {
        formatter(timeZone: timeZone).string(from: date)
    }

    // MARK: - Parse
    static func date(from text: String, timeZone: TimeZone = .current) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let formatter = formatter(timeZone: timeZone)
        guard let date = formatter.date(from: trimmed),
              formatter.string(from: date) == trimmed else { return nil }
        return date
    }
}
