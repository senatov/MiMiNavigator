// AppBuildInfo.swift
// MiMiNavigator

import Foundation

// MARK: - Build Metadata
enum AppBuildInfo {
    // The release date in the changelog can predate a local rebuild.
    static let buildNumber = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
    static let buildDate: String? = {
        let bundle = Bundle.main
        let stamp = bundle.url(forResource: "curr_version", withExtension: "asc")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        return stamp?.split(whereSeparator: \.isWhitespace).first.map(String.init)
    }()
    static let buildDetails = [buildNumber.map { "(\($0))" }, buildDate].compactMap { $0 }.joined(separator: "  ")

    // MARK: - Version String
    static func versionString() -> String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        return "V \(version) \(buildDetails)"
    }
}
