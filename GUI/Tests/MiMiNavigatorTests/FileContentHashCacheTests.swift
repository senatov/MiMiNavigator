import CacheKit
import CryptoKit
import FileModelKit
import Foundation
import SQLite3
import Testing

@testable import MiMiNavigator

// MARK: - File Content Hash Cache Tests
struct FileContentHashCacheTests {
    @Test func skipsExpensiveAutomaticDirectorySizeRoots() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        #expect(DirectorySizeService.isExpensiveAutomaticRoot(home))
        #expect(DirectorySizeService.isExpensiveAutomaticRoot(home.appendingPathComponent("Library")))
        #expect(
            DirectorySizeService.isExpensiveAutomaticRoot(
                home.appendingPathComponent("Library/CloudStorage/OneDrive-Personal")
            )
        )
        #expect(
            !DirectorySizeService.isExpensiveAutomaticRoot(
                home.appendingPathComponent("Library/CloudStorage/OneDrive-Personal/Documents")
            )
        )
        #expect(DirectorySizeService.isExpensiveAutomaticRoot(URL(fileURLWithPath: "/Library/Developer")))
        #expect(!DirectorySizeService.isExpensiveAutomaticRoot(FileManager.default.temporaryDirectory))
    }

    @Test func comparesStreamedContentsAndRevalidatesChanges() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FileContentHashCacheTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let firstURL = directory.appendingPathComponent("first.bin")
        let secondURL = directory.appendingPathComponent("second.bin")
        try Data("same-size-a".utf8).write(to: firstURL)
        try Data("same-size-b".utf8).write(to: secondURL)
        let cache = FileContentHashCache(store: nil, namespace: "test")
        #expect(await cache.contentsEqual(firstURL, secondURL) == false)
        try Data("same-size-a".utf8).write(to: secondURL)
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(2)],
            ofItemAtPath: secondURL.path
        )
        #expect(await cache.contentsEqual(firstURL, secondURL) == true)
    }
}

// MARK: - Icon Content Inspection Tests
struct IconContentInspectionTests {
    @Test func skipsCloudRootsWithoutRejectingSimilarLocalNames() {
        #expect(!IconContentInspection.allowsContentRead(path: "/Users/test/Library/CloudStorage/OneDrive/a.zip"))
        #expect(!IconContentInspection.allowsContentRead(path: "/Users/test/Library/Mobile Documents/a.zip"))
        #expect(IconContentInspection.allowsContentRead(path: "/Users/test/Library/CloudStorage-backup/a.zip"))
    }
    @Test func detectsLocalZipButSkipsCloudZipAndItsAlias() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let cloud = root.appendingPathComponent("Library/CloudStorage/Test")
        try FileManager.default.createDirectory(at: cloud, withIntermediateDirectories: true)
        let localURL = root.appendingPathComponent("local.zip")
        let cloudURL = cloud.appendingPathComponent("cloud.zip")
        let aliasURL = root.appendingPathComponent("alias.zip")
        let header = Data([0x50, 0x4b, 0x03, 0x04, 0, 0, 1, 0])
        try header.write(to: localURL)
        try header.write(to: cloudURL)
        try FileManager.default.createSymbolicLink(at: aliasURL, withDestinationURL: cloudURL)
        let results = await Task.detached {
            [localURL, cloudURL, aliasURL].map {
                IconContentInspection.inspect(url: $0, isDirectory: false).isEncrypted
            }
        }.value
        #expect(results == [true, false, false])
    }
}
// MARK: - Cleanup Scan Safety Tests
struct JunkScanSafetyTests {
    @Test func restoresOlderCleanupCandidatesWithoutModificationDates() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("older-cleanup-item.tmp")
        let candidate = JunkCandidate(url: url, kind: .temporary, reason: "old item", size: 12, group: nil)
        let encoded = try JSONEncoder().encode(candidate)
        var payload = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        payload.removeValue(forKey: "modified")
        let restored = try JSONDecoder().decode(JunkCandidate.self, from: JSONSerialization.data(withJSONObject: payload))
        #expect(restored.id == candidate.id)
        #expect(restored.modified == nil)
        #expect(restored.sortableDate == .distantPast)
    }

    @Test func resumesAfterTheLastCommittedDirectory() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("JunkScanCheckpoint-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let child = root.appendingPathComponent("next", isDirectory: true)
        let file = root.appendingPathComponent("one.bin")
        try FileManager.default.createDirectory(at: child, withIntermediateDirectories: true)
        try Data("one".utf8).write(to: file)
        let databaseURL = root.appendingPathComponent("checkpoint.sqlite")
        let first = JunkScanDatabase(databaseURL: databaseURL)
        #expect(try await first.beginTraversal(root: root) == 0)
        #expect(try await first.nextDirectory(root: root) == root)
        let record = JunkFileRecord(url: file, size: 3, modified: Date(timeIntervalSince1970: 1000))
        let batch = JunkDirectoryBatch(directory: root, childDirectories: [child], files: [record], candidates: [], visited: 2)
        try await first.saveDirectory(batch, root: root)
        let resumed = JunkScanDatabase(databaseURL: databaseURL)
        #expect(try await resumed.beginTraversal(root: root) == 2)
        #expect(try await resumed.nextDirectory(root: root) == child)
        #expect(try await resumed.traversalData(root: root).files.map(\.url) == [file])
        let last = JunkDirectoryBatch(directory: child, childDirectories: [], files: [], candidates: [], visited: 0)
        try await resumed.saveDirectory(last, root: root)
        #expect(try await resumed.nextDirectory(root: root) == nil)
        try await resumed.finishTraversal(root: root, candidates: [])
        let otherRoot = root.appendingPathComponent("other", isDirectory: true)
        let otherFile = otherRoot.appendingPathComponent("two.bin")
        try FileManager.default.createDirectory(at: otherRoot, withIntermediateDirectories: true)
        try Data("two".utf8).write(to: otherFile)
        #expect(try await resumed.beginTraversal(root: otherRoot) == 0)
        let otherRecord = JunkFileRecord(url: otherFile, size: 3, modified: Date(timeIntervalSince1970: 1000))
        let otherBatch = JunkDirectoryBatch(directory: otherRoot, childDirectories: [], files: [otherRecord], candidates: [], visited: 1)
        try await resumed.saveDirectory(otherBatch, root: otherRoot)
        try await resumed.finishTraversal(root: otherRoot, candidates: [])
        #expect(await resumed.globalDuplicateRecords().count == 2)
    }

    @Test func rollsBackFailedCommitAndRetriesPublishingTheSnapshot() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let database = JunkScanDatabase(databaseURL: directory.appendingPathComponent("cleanup.sqlite"))
        let root = directory.appendingPathComponent("root", isDirectory: true)
        let file = JunkFileRecord(url: root.appendingPathComponent("file"), size: 12, modified: .now)
        let batch = JunkDirectoryBatch(directory: root, childDirectories: [], files: [file], candidates: [], visited: 1)
        #expect(try await database.beginTraversal(root: root) == 0)
        try await database.executeTestSQL("""
            PRAGMA foreign_keys=ON;
            CREATE TABLE test_parent (id INTEGER PRIMARY KEY);
            CREATE TABLE test_child (parent INTEGER REFERENCES test_parent(id) DEFERRABLE INITIALLY DEFERRED);
            CREATE TRIGGER fail_scan_commit AFTER INSERT ON scan_files
            BEGIN INSERT INTO test_child VALUES (1); END;
            """)
        await #expect(throws: JunkScanError.self) {
            try await database.saveDirectory(batch, root: root)
        }
        #expect(try await database.nextDirectory(root: root) == root)
        #expect(try await database.beginTraversal(root: root) == 0)
        #expect(try await database.traversalData(root: root).files.isEmpty)
        try await database.executeTestSQL("DROP TRIGGER fail_scan_commit")
        try await database.saveDirectory(batch, root: root)
        try await database.executeTestSQL("""
            CREATE TRIGGER reject_snapshot BEFORE INSERT ON snapshots
            BEGIN SELECT RAISE(ABORT, 'snapshot write failed'); END;
            """)
        await #expect(throws: JunkScanError.self) {
            try await database.finishTraversal(root: root, candidates: [])
        }
        #expect(try await database.beginTraversal(root: root) == 1)
        #expect(try await database.nextDirectory(root: root) == nil)
        #expect(try await database.traversalData(root: root).files.map(\.url) == [file.url])
        try await database.executeTestSQL("DROP TRIGGER reject_snapshot")
        try await database.finishTraversal(root: root, candidates: [])
        #expect(try await database.beginTraversal(root: root) == 0)
    }

    @Test func rejectsDuplicateWhoseContentsChanged() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("JunkDuplicateSafety-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("copy.bin")
        let original = Data("same-size-a".utf8)
        try original.write(to: file)
        let digest = SHA256.hash(data: original).map { String(format: "%02x", $0) }.joined()
        let candidate = JunkCandidate(url: file, kind: .duplicate, reason: "test", size: Int64(original.count), group: "\(original.count):\(digest)")
        #expect(await JunkScanEngine.stillMatchesCandidate(candidate, access: .full, authorizedRoots: [root], excludedPaths: []))
        try Data("same-size-b".utf8).write(to: file)
        #expect(!(await JunkScanEngine.stillMatchesCandidate(candidate, access: .full, authorizedRoots: [root], excludedPaths: [])))
    }

    @Test func excludesDevelopmentTreeFromCleanupCandidates() throws {
        let path = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Develop/Project/Sources/Copy.swift").path
        #expect(JunkScanEngine.shouldExclude(path))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("JunkRepositoryGuard-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root.appendingPathComponent(".git", isDirectory: true), withIntermediateDirectories: true)
        #expect(JunkScanEngine.shouldExclude(root.appendingPathComponent("Sources/Copy.swift").path))
        let cloud = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("My Drive/Public/Photo.jpg").path
        #expect(JunkScanEngine.shouldExclude(cloud))
    }

    @Test func cleanupSkipsProtectedMediaLibrariesWithLimitedOrFullAccess() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let music = home.appendingPathComponent("Music")
        let library = music.appendingPathComponent("Music/Music Library.musiclibrary")
        let otherMusic = home.appendingPathComponent("Music Projects")
        let relocatedLibrary = otherMusic.appendingPathComponent("Custom.musiclibrary/Database")
        let movies = home.appendingPathComponent("Movies")
        let tv = movies.appendingPathComponent("TV")
        let relocatedTVLibrary = movies.appendingPathComponent("Custom.tvlibrary/Database")
        for access in [JunkScanAccess.limited, .full] {
            #expect(!JunkScanScope.mayInspect(music.path, from: home, access: access))
            #expect(!JunkScanScope.mayInspect(library.path, from: music, access: access))
            #expect(!JunkScanScope.mayInspect(relocatedLibrary.path, from: home, access: access))
            #expect(!JunkScanScope.mayInspect(tv.path, from: home, access: access))
            #expect(!JunkScanScope.mayInspect(relocatedTVLibrary.path, from: home, access: access))
            #expect(!JunkScanEngine.isSafeRoot(music.path, access: access, authorizedRoots: [music]))
            #expect(!JunkScanEngine.isSafeRoot(tv.path, access: access, authorizedRoots: [tv]))
        }
        #expect(!JunkScanScope.isProtectedMediaLibraryPath(otherMusic.path))
        #expect(JunkScanEngine.shouldExclude(music.path))
        #expect(JunkScanEngine.shouldExclude(relocatedLibrary.path))
        #expect(JunkScanEngine.shouldExclude(tv.path))
        #expect(JunkScanEngine.shouldExclude(relocatedTVLibrary.path))
        #expect(!JunkScanScope.isProtectedMediaLibraryPath(movies.appendingPathComponent("TV Projects").path))
    }

    @Test func onlySuggestsOldFoldersThatRemainEmpty() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("JunkEmptyFolder-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #expect(!JunkScanEngine.isEligibleEmptyFolder(folder))
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-100 * 86400)], ofItemAtPath: folder.path)
        #expect(JunkScanEngine.isEligibleEmptyFolder(folder))
        try Data("keep".utf8).write(to: folder.appendingPathComponent("keep.txt"))
        #expect(!JunkScanEngine.isEligibleEmptyFolder(folder))
    }
}

// MARK: - Recent directory cache tests
struct RecentDirectoryCacheTests {
    // MARK: - Reopen a persisted listing and reject changed directories
    @Test func restoresRowsAcrossStoreInstancesAndRejectsDirectoryChanges() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let directory = root.appendingPathComponent("folder", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let database = root.appendingPathComponent("cache.sqlite")
        let writer = RecentDirectoryCache(store: try PersistentCacheStore(databaseURL: database))
        let file = directory.appendingPathComponent("a.jpg")
        try Data([1, 2, 3]).write(to: file)
        let source = CustomFile(path: file.path)
        let stamp = try #require(RecentDirectoryCache.Stamp(directory.path))
        await writer.storeListing([DirectoryListingRow(file: source)], at: directory.path, showHidden: false, stamp: stamp, scannedAt: Date())
        await writer.rememberViewMode(.thumbnail, at: directory.path)
        let reader = RecentDirectoryCache(store: try PersistentCacheStore(databaseURL: database))
        let cached = try #require(await reader.listing(at: directory.path, showHidden: false)?.first)
        #expect(cached.id == source.id)
        #expect(cached.sizeInBytes == 3)
        #expect(cached.modifiedDate == source.modifiedDate)
        #expect(await reader.listing(at: directory.path, showHidden: true) == nil)
        try FileManager.default.moveItem(at: file, to: directory.appendingPathComponent("b.jpg"))
        #expect(await reader.listing(at: directory.path, showHidden: false) == nil)
        #expect(await reader.viewMode(at: directory.path) == .thumbnail)
    }

    // MARK: - Reject expired listings even when their directory still matches
    @Test func expiresListingAfterThreeDays() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let directory = root.appendingPathComponent("folder", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let database = root.appendingPathComponent("cache.sqlite")
        let cache = RecentDirectoryCache(store: try PersistentCacheStore(databaseURL: database))
        let stamp = try #require(RecentDirectoryCache.Stamp(directory.path))
        await cache.storeListing([], at: directory.path, showHidden: false, stamp: stamp, scannedAt: Date().addingTimeInterval(-259_201))
        #expect(await cache.listing(at: directory.path, showHidden: false) == nil)
    }
}

// MARK: - S3FileAccessTests
struct S3FileAccessTests {
    // MARK: - Match the published AWS GET signature
    @Test
    func signsAWSReferenceRequest() throws {
        let endpoint = try #require(URLComponents(string: "https://examplebucket.s3.amazonaws.com"))
        let now = try Date.ISO8601FormatStyle().parse("2013-05-24T00:00:00Z")
        let emptyHash = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        let request = try S3RequestSigner.request(
            method: "GET", endpoint: endpoint, path: "/test.txt", region: "us-east-1",
            accessKey: "AKIAIOSFODNN7EXAMPLE", secretKey: "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY",
            payloadHash: emptyHash, headers: ["range": "bytes=0-9"], now: now
        )
        let signature = "f0e8bdb87c964420e857bd35b5d6ed310bd44f0170aba48dd91039c6036bdb41"
        #expect(request.value(forHTTPHeaderField: "Authorization")?.hasSuffix("Signature=" + signature) == true)
    }

    // MARK: - Verify pagination, exact URL encoding and conditional writes
    @Test
    func copiesObjectsFromAndToAPaginatedPrefix() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Fixture.self]
        let provider = S3FileProvider(profileID: UUID(), region: "us-east-1", configuration: configuration)
        try await provider.connect(host: "s3.invalid", port: 9443, user: "fixture-access", password: "fixture-secret", remotePath: "/backups/photos")
        #expect(!provider.mountPath.contains("fixture-access"))
        let files = try await provider.listDirectory("/backups/photos")
        #expect(Set(files.map(\.name)) == ["café +#.jpg", "nested", "second.txt"])
        #expect(files.first(where: { $0.name == "nested" })?.isDirectory == true)
        let object = try #require(files.first(where: { $0.name == "café +#.jpg" }))
        let downloaded = try await provider.downloadFile(remotePath: object.path)
        defer { try? FileManager.default.removeItem(at: downloaded.deletingLastPathComponent()) }
        #expect(try Data(contentsOf: downloaded) == Data("fixture".utf8))
        await #expect(throws: CocoaError.self) {
            try await provider.downloadToLocal(remotePath: object.path, localPath: downloaded.path, recursive: false)
        }
        try await provider.uploadToRemote(localPath: downloaded.path, remotePath: "/backups/photos/new +#.jpg", recursive: false)
        await #expect(throws: S3FileProvider.Failure.self) {
            try await provider.uploadToRemote(localPath: downloaded.path, remotePath: object.path, recursive: false)
        }
        await #expect(throws: RemoteProviderError.self) {
            _ = try await provider.listDirectory("/backups/outside")
        }
        await #expect(throws: S3FileProvider.Failure.self) {
            try await provider.deleteItem(at: object.path, recursive: false)
        }
        await provider.disconnect()
        #expect(!provider.isConnected)
    }

    // MARK: - In-process HTTPS response fixture
    private final class Fixture: URLProtocol {
        override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "s3.invalid" }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func stopLoading() {}

        // MARK: - Respond to the signed request
        override func startLoading() {
            guard let url = request.url, let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                  components.scheme == "https", components.port == 9443,
                  request.value(forHTTPHeaderField: "Host") == "s3.invalid:9443",
                  request.value(forHTTPHeaderField: "Authorization")?.contains("/us-east-1/s3/aws4_request") == true else {
                respond(400)
                return
            }
            switch (request.httpMethod, components.percentEncodedPath) {
                case ("GET", "/backups"):
                    respondToListing(components)
                case ("GET", "/backups/photos/caf%C3%A9%20%2B%23.jpg"):
                    respond(200, "fixture")
                case ("PUT", "/backups/photos/new%20%2B%23.jpg"):
                    let protected = request.value(forHTTPHeaderField: "If-None-Match") == "*"
                    let signedPayload = request.value(forHTTPHeaderField: "x-amz-content-sha256")?.count == 64
                    respond(protected && signedPayload ? 200 : 400)
                case ("PUT", "/backups/photos/caf%C3%A9%20%2B%23.jpg"):
                    respond(412)
                default:
                    respond(404)
            }
        }

        // MARK: - Return two pages with an opaque continuation token
        private func respondToListing(_ components: URLComponents) {
            guard let query = components.percentEncodedQuery else { respond(400); return }
            switch query {
                case "delimiter=%2F&encoding-type=url&list-type=2&max-keys=1&prefix=photos%2F":
                    respond(200, "<ListBucketResult><IsTruncated>false</IsTruncated></ListBucketResult>")
                case "delimiter=%2F&encoding-type=url&list-type=2&prefix=photos%2F":
                    respond(200, """
                    <ListBucketResult xmlns="http://s3.amazonaws.com/doc/2006-03-01/">
                      <IsTruncated>true</IsTruncated><NextContinuationToken>A+/=</NextContinuationToken>
                      <EncodingType>url</EncodingType>
                      <Contents><Key>photos%2Fcaf%C3%A9%20%2B%23.jpg</Key><Size>7</Size></Contents>
                      <Contents><Key>photos%2F..</Key><Size>99</Size></Contents>
                      <CommonPrefixes><Prefix>photos%2Fnested%2F</Prefix></CommonPrefixes>
                    </ListBucketResult>
                    """)
                case "continuation-token=A%2B%2F%3D&delimiter=%2F&encoding-type=url&list-type=2&prefix=photos%2F":
                    respond(200, """
                    <ListBucketResult><IsTruncated>false</IsTruncated>
                      <Contents><Key>photos/second.txt</Key><Size>9</Size></Contents>
                      <Contents><Key>elsewhere/outside.txt</Key><Size>9</Size></Contents>
                    </ListBucketResult>
                    """)
                default:
                    respond(400)
            }
        }

        // MARK: - Deliver the stub response
        private func respond(_ status: Int, _ body: String = "") {
            guard let url = request.url,
                  let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else {
                client?.urlProtocol(self, didFailWithError: URLError(.badURL))
                return
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }
}


// MARK: - Inject Database Failures
private extension JunkScanDatabase {
    func executeTestSQL(_ sql: String) throws {
        let handle = try #require(database)
        try check(sqlite3_exec(handle, sql, nil, nil, nil), operation: "inject test database failure")
    }
}
