// AppBuildInfo.swift
// MiMiNavigator

import Foundation

// MARK: - Build Metadata
enum AppBuildInfo {
    // The release date in the changelog can predate a local rebuild.
    static let buildDetails: String = {
        let bundle = Bundle.main
        let stamp = bundle.url(forResource: "curr_version", withExtension: "asc")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        let date = stamp?.split(whereSeparator: \.isWhitespace).first.map(String.init)
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        return [build.map { "(\($0))" }, date].compactMap { $0 }.joined(separator: "  ")
    }()

    // MARK: - Version String
    static func versionString() -> String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        return "V \(version) \(buildDetails)"
    }
}
