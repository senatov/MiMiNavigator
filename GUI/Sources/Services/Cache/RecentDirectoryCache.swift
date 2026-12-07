import CacheKit
import Darwin
import FileModelKit
import Foundation

// MARK: - Recent directory cache
actor RecentDirectoryCache {
    static let shared = RecentDirectoryCache()
    private static let lifetime: TimeInterval = 3 * 24 * 60 * 60
    private static let listingNamespace = "directory-listing-v1"
    private static let modeNamespace = "directory-view-mode-v1"
    private static let listingBudget = 64 * 1024 * 1024
    private let store: PersistentCacheStore?

    // MARK: - Initialize storage
    init(store: PersistentCacheStore? = ApplicationPersistentCache.shared) {
        self.store = store
    }

    // MARK: - Check whether a directory can use the persisted local listing
    nonisolated static func supports(_ path: String) -> Bool {
        guard path.hasPrefix("/") else { return false }
        let url = URL(fileURLWithPath: path, isDirectory: true)
        return !AppState.isAppManagedNetworkMountPath(url) && !AppState.isMountedVolumeRootPath(path)
    }

    // MARK: - Directory identity and modification stamp
    struct Stamp: Codable, Equatable, Sendable {
        let device: Int32
        let inode: UInt64
        let createdSeconds: Int
        let createdNanoseconds: Int
        let modifiedSeconds: Int
        let modifiedNanoseconds: Int

        // MARK: - Read directory metadata without enumerating its contents
        init?(_ path: String) {
            guard RecentDirectoryCache.supports(path) else { return nil }
            var info = stat()
            guard stat(path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR,
                  access(path, R_OK | X_OK) == 0 else { return nil }
            device = info.st_dev
            inode = info.st_ino
            createdSeconds = info.st_birthtimespec.tv_sec
            createdNanoseconds = info.st_birthtimespec.tv_nsec
            modifiedSeconds = info.st_mtimespec.tv_sec
            modifiedNanoseconds = info.st_mtimespec.tv_nsec
        }
    }

    // MARK: - Read a matching recent listing
    func listing(at path: String, showHidden: Bool) async -> [CustomFile]? {
        let key = Self.listingKey(path, showHidden: showHidden)
        do {
            guard let store, let entry = try await store.entry(namespace: Self.listingNamespace, key: key),
                  let metadata = entry.metadata,
                  let stamp = Stamp(path),
                  try PropertyListDecoder().decode(Stamp.self, from: metadata) == stamp else { return nil }
            let rows = try PropertyListDecoder().decode([DirectoryListingRow].self, from: entry.payload)
            log.info("[DirectoryCache] restored \(rows.count) rows for '\(path)'")
            return rows.map(CustomFile.init(listing:))
        } catch {
            log.warning("[DirectoryCache] read failed for '\(path)': \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: - Save a completed listing if the directory stayed stable during the scan
    func storeListing(_ rows: [DirectoryListingRow], at path: String, showHidden: Bool, stamp: Stamp, scannedAt: Date) async {
        guard let store, Stamp(path) == stamp else { return }
        let key = Self.listingKey(path, showHidden: showHidden)
        do {
            if let existing = try await store.entry(namespace: Self.listingNamespace, key: key),
               let expires = existing.expiresAt, expires >= scannedAt.addingTimeInterval(Self.lifetime) { return }
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            let payload = try encoder.encode(rows)
            guard payload.count <= Self.listingBudget else { return }
            try await store.set(
                namespace: Self.listingNamespace, key: key, payload: payload,
                metadata: encoder.encode(stamp), expiresAt: scannedAt.addingTimeInterval(Self.lifetime)
            )
            try await store.prune(namespace: Self.listingNamespace, policy: .init(
                maximumIdleAge: Self.lifetime, maximumEntryCount: 256, maximumTotalCost: Self.listingBudget
            ))
        } catch {
            log.warning("[DirectoryCache] write failed for '\(path)': \(error.localizedDescription)")
        }
    }

    // MARK: - Load the last view mode for a directory
    func viewMode(at path: String) async -> PanelViewMode? {
        guard let entry = try? await store?.entry(namespace: Self.modeNamespace, key: Self.pathKey(path)) else { return nil }
        return PanelViewMode(rawValue: String(decoding: entry.payload, as: UTF8.self))
    }

    // MARK: - Remember the view mode independently of the listing
    func rememberViewMode(_ mode: PanelViewMode, at path: String) async {
        guard let store else { return }
        do {
            try await store.set(
                namespace: Self.modeNamespace, key: Self.pathKey(path), payload: Data(mode.rawValue.utf8),
                expiresAt: Date().addingTimeInterval(Self.lifetime)
            )
            try await store.prune(namespace: Self.modeNamespace, policy: .init(maximumIdleAge: Self.lifetime, maximumEntryCount: 2_048))
        } catch {
            log.warning("[DirectoryCache] view mode write failed for '\(path)': \(error.localizedDescription)")
        }
    }

    // MARK: - Build a listing key for the current hidden-files setting
    private static func listingKey(_ path: String, showHidden: Bool) -> String {
        (showHidden ? "all:" : "visible:") + pathKey(path)
    }

    // MARK: - Normalize equivalent directory paths
    private static func pathKey(_ path: String) -> String {
        URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL.path
    }
}
