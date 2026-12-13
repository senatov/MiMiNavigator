import Foundation

// MARK: - Edited Name Policy
/// Apply to rename proposals only. Source paths and undo destinations must stay exact.
enum EditedNamePolicy {
    // MARK: - Normalize before validation and conflict detection
    static func normalized(_ input: String) -> String {
        var visible = String.UnicodeScalarView()
        for character in input {
            let scalars = character.unicodeScalars
            for scalar in scalars {
                if scalar.properties.isDefaultIgnorableCodePoint {
                    // Keep presentation selectors and joiners inside visible emoji.
                    guard let first = scalars.first, first.properties.isEmoji, first != scalar,
                          scalar.properties.isVariationSelector || (scalar == "\u{200D}" && scalars.last != scalar) else { continue }
                } else if CharacterSet.controlCharacters.contains(scalar) || scalar == "\u{FFFD}" {
                    continue
                }
                visible.append(scalar)
            }
        }
        return String(visible).components(separatedBy: ".")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .joined(separator: ".")
            .precomposedStringWithCanonicalMapping
    }
}
