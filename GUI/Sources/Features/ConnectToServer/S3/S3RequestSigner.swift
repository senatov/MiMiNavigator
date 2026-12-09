// S3RequestSigner.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.

import CryptoKit
import Foundation

// MARK: - S3RequestSigner
enum S3RequestSigner {
    // MARK: - Build and sign an S3 HTTPS request
    static func request(
        method: String, endpoint: URLComponents, path: String, query: [URLQueryItem] = [],
        region: String, accessKey: String, secretKey: String, payloadHash: String = "UNSIGNED-PAYLOAD",
        headers: [String: String] = [:], now: Date = .now
    ) throws -> URLRequest {
        var components = endpoint
        let canonicalPath = encode(path, preservingSlashes: true)
        let encodedQuery = query.map { (name: encode($0.name), value: encode($0.value ?? "")) }
        let sortedQuery = encodedQuery.sorted { lhs, rhs in
            lhs.name == rhs.name ? lhs.value < rhs.value : lhs.name < rhs.name
        }
        let canonicalQuery = sortedQuery.map { "\($0.name)=\($0.value)" }.joined(separator: "&")
        components.percentEncodedPath = canonicalPath
        components.percentEncodedQuery = canonicalQuery.isEmpty ? nil : canonicalQuery
        guard components.scheme == "https", components.user == nil, components.password == nil,
              let url = components.url, let host = url.host, !host.isEmpty else { throw RemoteProviderError.invalidURL }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let timestamp = formatter.string(from: now)
        let day = String(timestamp.prefix(8))
        let scope = "\(day)/\(region)/s3/aws4_request"
        let authority = components.port.map { "\(host):\($0)" } ?? host
        var signed = headers
        signed["host"] = authority
        signed["x-amz-content-sha256"] = payloadHash
        signed["x-amz-date"] = timestamp
        let names = signed.keys.sorted()
        let signedHeaders = names.joined(separator: ";")
        let canonicalHeaders = names.map { "\($0):\(signed[$0] ?? "")\n" }.joined()
        let canonical = [method, canonicalPath, canonicalQuery, canonicalHeaders, signedHeaders, payloadHash].joined(separator: "\n")
        let stringToSign = "AWS4-HMAC-SHA256\n\(timestamp)\n\(scope)\n\(digest(canonical))"
        let dateKey = hmac(Data(("AWS4" + secretKey).utf8), day)
        let signingKey = hmac(hmac(hmac(dateKey, region), "s3"), "aws4_request")
        let signature = hex(hmac(signingKey, stringToSign))
        var request = URLRequest(url: url)
        request.httpMethod = method
        for (name, value) in signed {
            request.setValue(value, forHTTPHeaderField: name)
        }
        request.setValue("AWS4-HMAC-SHA256 Credential=\(accessKey)/\(scope), SignedHeaders=\(signedHeaders), Signature=\(signature)",
                         forHTTPHeaderField: "Authorization")
        return request
    }

    // MARK: - Encode the UTF-8 bytes using S3 canonical URI rules
    private static func encode(_ value: String, preservingSlashes: Bool = false) -> String {
        value.utf8.map { byte in
            switch byte {
                case 48...57, 65...90, 97...122, 45, 46, 95, 126: return String(UnicodeScalar(byte))
                case 47 where preservingSlashes: return "/"
                default: return String(format: "%%%02X", byte)
            }
        }.joined()
    }

    // MARK: - Hash an upload without loading the file into memory
    static func fileDigest(_ url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        while let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty {
            try Task.checkCancellation()
            hash.update(data: chunk)
        }
        return hex(hash.finalize())
    }

    // MARK: - Hash a canonical request
    private static func digest(_ value: String) -> String {
        hex(SHA256.hash(data: Data(value.utf8)))
    }

    // MARK: - Derive a signing key
    private static func hmac(_ key: Data, _ value: String) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: Data(value.utf8), using: SymmetricKey(data: key)))
    }

    // MARK: - Encode a digest
    private static func hex(_ bytes: some Sequence<UInt8>) -> String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }
}
