import Foundation

// MARK: - Configuration text
extension String {
    // MARK: - Trim configuration input
    var trimmedConfigurationInput: String {
        trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.controlCharacters))
    }
}
