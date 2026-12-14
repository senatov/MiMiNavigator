import Foundation

// MARK: - AttributeTarget
struct AttributeTarget: Sendable {
    static let dates = [ATTR_CMN_CRTIME, ATTR_CMN_MODTIME, ATTR_CMN_ACCTIME]
    static let lock = UInt32(UF_IMMUTABLE)
    let url: URL
    let device: dev_t
    let inode: ino_t
    let times: [Date]
    let owner: UInt32
    let group: UInt32
    let mode: UInt32
    let flags: UInt32
    let editable: Set<Int32>
    let canUnlock: Bool
    let needsAdmin: Bool
    var locked: Bool { flags & Self.lock != 0 }
    var volumePath: String { "/.vol/\(device)/\(inode)" }

    // MARK: - Inspect without following links
    init(_ url: URL, fd: Int32) throws {
        var info = stat()
        var volume = statfs()
        guard fstat(fd, &info) == 0, fstatfs(fd, &volume) == 0 else { throw Self.failure }
        guard [S_IFREG, S_IFDIR].contains(info.st_mode & S_IFMT) else { throw POSIXError(.ENOTSUP) }
        self.url = url
        device = info.st_dev
        inode = info.st_ino
        owner = info.st_uid
        group = info.st_gid
        flags = info.st_flags
        mode = UInt32(info.st_mode & 0o7777)
        times = [info.st_birthtimespec, info.st_mtimespec, info.st_atimespec].map {
            Date(timeIntervalSince1970: Double($0.tv_sec) + Double($0.tv_nsec) / 1e9)
        }
        let root = geteuid() == 0
        let owns = root || geteuid() == owner
        let writable = volume.f_flags & UInt32(MNT_RDONLY) == 0
            && flags & UInt32(SF_IMMUTABLE | SF_APPEND | SF_RESTRICTED) == 0
        let unix = volume.f_flags & UInt32(MNT_IGNORE_OWNERSHIP) == 0
        let locked = flags & UInt32(UF_IMMUTABLE | UF_APPEND) != 0
        let supported = Self.supportedAttributes(fd)
        let unlockable = writable && flags & Self.lock != 0 && flags & UInt32(UF_APPEND) == 0
            && supported & UInt32(ATTR_CMN_FLAGS) != 0
        needsAdmin = !owns
        var check = stat()
        canUnlock = unlockable && (owns || (lstat("/.vol/\(info.st_dev)/\(info.st_ino)", &check) == 0
            && check.st_dev == info.st_dev && check.st_ino == info.st_ino))
        var allowed = Set<Int32>()
        if writable && !locked {
            if access(url.path, _WATTR_OK) == 0 {
                allowed.formUnion(Self.dates)
                if owns { allowed.insert(ATTR_CMN_FLAGS) }
            }
            if unix && access(url.path, _WPERM_OK) == 0 {
                allowed.insert(ATTR_CMN_ACCESSMASK)
                if owns { allowed.insert(ATTR_CMN_GRPID) }
            }
            if unix && root { allowed.insert(ATTR_CMN_OWNERID) }
        }
        editable = allowed.filter { supported & UInt32($0) != 0 }
    }

    // MARK: - Native volume attributes
    private static func supportedAttributes(_ fd: Int32) -> UInt32 {
        var request = attrlist()
        request.bitmapcount = UInt16(ATTR_BIT_MAP_COUNT)
        request.volattr = UInt32(ATTR_VOL_INFO) | UInt32(ATTR_VOL_ATTRIBUTES)
        // Length followed by the valid and native attribute sets.
        var words = [UInt32](repeating: 0, count: 11)
        guard fgetattrlist(fd, &request, &words, 44, 0) == 0 else { return 0 }
        return words[6]
    }

    static var failure: POSIXError { POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }

    // MARK: - Pin the item for inspection and mutation
    static func withItem<T>(_ url: URL, perform: (AttributeTarget, Int32) throws -> T) throws -> T {
        guard url.isFileURL else { throw POSIXError(.ENOTSUP) }
        let fd = open(url.path, O_EVTONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw failure }
        defer { close(fd) }
        return try perform(Self(url, fd: fd), fd)
    }

    // MARK: - Load selection
    static func load(_ urls: [URL]) throws -> [Self] {
        try urls.map { try withItem($0) { item, _ in item } }
    }

    // MARK: - Apply and verify
    func apply(_ edit: AttributeEdit) throws {
        try Self.withItem(url) { current, fd in
            guard current.device == device, current.inode == inode else { throw POSIXError(.ESTALE) }
            let values = try edit.values(for: current)
            var request = attrlist()
            request.bitmapcount = UInt16(ATTR_BIT_MAP_COUNT)
            var bytes = Data()
            // Darwin requires packed fields in ascending attribute order.
            for key in values.keys.sorted() {
                request.commonattr |= UInt32(key)
                if Self.dates.contains(key) {
                    var time = timespec(tv_sec: Int(values[key]!), tv_nsec: 0)
                    withUnsafeBytes(of: &time) { bytes.append(contentsOf: $0) }
                } else {
                    var value = UInt32(values[key]!)
                    withUnsafeBytes(of: &value) { bytes.append(contentsOf: $0) }
                }
            }
            guard !bytes.isEmpty else { return }
            try bytes.withUnsafeMutableBytes { raw in
                guard fsetattrlist(fd, &request, raw.baseAddress!, raw.count, 0) == 0 else { throw Self.failure }
            }
            let after = try Self(url, fd: fd)
            var actual = [ATTR_CMN_OWNERID: Int64(after.owner), ATTR_CMN_GRPID: Int64(after.group),
                          ATTR_CMN_ACCESSMASK: Int64(after.mode), ATTR_CMN_FLAGS: Int64(after.flags)]
            for (key, date) in zip(Self.dates, after.times) { actual[key] = Int64(date.timeIntervalSince1970) }
            guard values.allSatisfy({ actual[$0.key] == $0.value }) else { throw POSIXError(.EIO) }
        }
    }
}

// MARK: - AttributeEdit
struct AttributeEdit: Sendable {
    var dates = [Int32: Date]()
    var permissions = [UInt32: Bool]()
    var flags = [UInt32: Bool]()
    var owner: UInt32?
    var group: UInt32?
    var empty: Bool { dates.isEmpty && permissions.isEmpty && flags.isEmpty && owner == nil && group == nil }

    // MARK: - Merge only explicit changes
    func values(for item: AttributeTarget) throws -> [Int32: Int64] {
        var result = dates.mapValues { Int64(floor($0.timeIntervalSince1970)) }
        result[ATTR_CMN_OWNERID] = owner.map(Int64.init)
        result[ATTR_CMN_GRPID] = group.map(Int64.init)
        if !permissions.isEmpty { result[ATTR_CMN_ACCESSMASK] = merge(item.mode, permissions) }
        if !flags.isEmpty {
            if item.canUnlock && !item.needsAdmin {
                guard flags.allSatisfy({ !$0.value && $0.key == AttributeTarget.lock }) else {
                    throw POSIXError(.EPERM)
                }
                result[ATTR_CMN_FLAGS] = merge(item.flags, flags)
            } else if item.editable.contains(ATTR_CMN_FLAGS) {
                result[ATTR_CMN_FLAGS] = merge(item.flags, flags)
            } else { throw POSIXError(.EPERM) }
        }
        guard result.keys.allSatisfy({ $0 == ATTR_CMN_FLAGS || item.editable.contains($0) }) else {
            throw POSIXError(.EPERM)
        }
        return result
    }

    // MARK: - Preserve untouched bits
    private func merge(_ original: UInt32, _ changes: [UInt32: Bool]) -> Int64 {
        Int64(changes.reduce(original) { $1.value ? $0 | $1.key : $0 & ~$1.key })
    }
}
