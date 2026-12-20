import Foundation

// MARK: - HomebrewAccess
enum HomebrewAccess {
    // MARK: - Check the installation owner and shared writable directories
    static func issue(for executable: String, userID: uid_t = getuid()) -> String? {
        let manager = FileManager.default
        let prefix = URL(fileURLWithPath: executable).deletingLastPathComponent().deletingLastPathComponent()
        let locks = prefix.appendingPathComponent("var/homebrew/locks")
        let advice = "Ask the Homebrew owner to run the command from their account, then check the tools again."
        for directory in [prefix.appendingPathComponent("Cellar"), locks] {
            var target = directory
            while target != prefix && !manager.fileExists(atPath: target.path) {
                target.deleteLastPathComponent()
            }
            guard let attributes = try? manager.attributesOfItem(atPath: target.path),
                  let owner = attributes[.ownerAccountID] as? NSNumber, owner.uint32Value == userID,
                  manager.isWritableFile(atPath: target.path), manager.isExecutableFile(atPath: target.path)
            else { return "This account cannot manage Homebrew at \(target.path). \(advice)" }
        }
        if manager.fileExists(atPath: locks.path) {
            guard let entries = try? manager.contentsOfDirectory(at: locks, includingPropertiesForKeys: nil),
                  !entries.contains(where: { $0.pathExtension == "lock" && !manager.isWritableFile(atPath: $0.path) })
            else { return "This account cannot write Homebrew locks in \(locks.path). \(advice)" }
        }
        return nil
    }
}
