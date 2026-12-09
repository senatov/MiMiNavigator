// S3Listing.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.

import FileModelKit
import Foundation

// MARK: - S3Listing
final class S3Listing: NSObject, XMLParserDelegate {
    private var stack: [String] = []
    private var text = ""
    private var key = ""
    private var size: Int64 = 0
    private var modified: Date?
    private var encoded = false
    private var validRoot = false
    private var objects: [RemoteFileItem] = []
    private var prefixes: [String] = []
    private var truncated: Bool?
    private var token: String?
    private let prefix: String
    private let bucket: String

    // MARK: - Initialize page decoder
    init(bucket: String, prefix: String) {
        self.bucket = bucket
        self.prefix = prefix
    }

    // MARK: - Parse one page
    func parse(_ data: Data) throws -> (files: [RemoteFileItem], next: String?) {
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = self
        guard parser.parse(), validRoot, let truncated,
              !truncated || token?.isEmpty == false else { throw RemoteProviderError.listingFailed }
        let folders = prefixes.compactMap { item(key: $0, directory: true, size: 0, modified: nil) }
        let files = objects.compactMap { item(key: $0.path, directory: false, size: $0.size, modified: $0.modified) }
        return (folders + files, truncated ? token : nil)
    }

    // MARK: - Track listing elements
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
                attributes: [String: String]) {
        stack.append(name)
        text = ""
        if stack == ["ListBucketResult"] { validRoot = true }
        if stack == ["ListBucketResult", "Contents"] {
            key = ""
            size = 0
            modified = nil
        }
    }

    // MARK: - Accumulate text
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    // MARK: - Read listing fields
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        switch stack {
            case ["ListBucketResult", "EncodingType"]: encoded = text == "url"
            case ["ListBucketResult", "IsTruncated"]:
                if text == "true" || text == "false" { truncated = text == "true" }
            case ["ListBucketResult", "NextContinuationToken"]: token = text
            case ["ListBucketResult", "CommonPrefixes", "Prefix"]: prefixes.append(text)
            case ["ListBucketResult", "Contents", "Key"]: key = text
            case ["ListBucketResult", "Contents", "Size"]: size = Int64(text) ?? 0
            case ["ListBucketResult", "Contents", "LastModified"]:
                modified = (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text))
                    ?? (try? Date.ISO8601FormatStyle().parse(text))
            case ["ListBucketResult", "Contents"]:
                objects.append(RemoteFileItem(name: "", path: key, isDirectory: false, size: size, modified: modified, permissions: nil))
            default: break
        }
        stack.removeLast()
        text = ""
    }

    // MARK: - Keep only direct children representable in a file panel
    private func item(key: String, directory: Bool, size: Int64, modified: Date?) -> RemoteFileItem? {
        guard let decoded = encoded ? key.removingPercentEncoding : key,
              decoded.utf8.starts(with: prefix.utf8) else { return nil }
        let suffix = String(decoding: decoded.utf8.dropFirst(prefix.utf8.count), as: UTF8.self)
        let name = directory && suffix.hasSuffix("/") ? String(suffix.dropLast()) : suffix
        guard S3FileProvider.isRepresentableName(name) else { return nil }
        return RemoteFileItem(name: name, path: "/\(bucket)/\(prefix)\(name)", isDirectory: directory,
                              size: size, modified: modified, permissions: nil)
    }
}
