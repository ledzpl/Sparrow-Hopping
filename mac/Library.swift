import CryptoKit
import Foundation
import Security

/// One meeting as it is kept. The title comes from the moment it started.
struct Record: Codable, Identifiable {
    var id: UUID
    var started: Date
    var length: Int
    var meeting: Meeting
    /// Raised when an older app could no longer read the file correctly.
    static let current = 1
    var version: Int? = Record.current

    var title: String { Self.title(started) }

    static func title(_ date: Date, korean: Bool = Language.korean) -> String {
        let format = DateFormatter()
        format.calendar = Calendar(identifier: .gregorian)
        format.locale = Locale(identifier: korean ? "ko_KR" : "en_US_POSIX")
        format.dateFormat = korean ? "yyyy년 M월 d일 HH시 mm분" : "MMMM d, yyyy 'at' HH:mm"
        return format.string(from: date)
    }
}

/// Meetings kept on this Mac. Text and sound are only ever written encrypted, and
/// the file names and dates are all that can be read without the key.
final class Library {
    struct Entry: Identifiable {
        let id: UUID
        /// Nil if the file is damaged or belongs to another key.
        let record: Record?
        let hasAudio: Bool
        /// Written by a later version of the app. Not damaged.
        var newer = false
        /// There is sound, still in pieces that `recover` could not put together yet.
        var waiting = false
    }

    enum Failure: Error { case keyRefused, keyMissing, unreadable }

    /// Saving, reading and the wait for a keychain answer all happen here in order.
    let queue = DispatchQueue(label: "meeting library", qos: .userInitiated)
    private let folder: URL
    /// Asked with true only when a first key may be made.
    private let findKey: KeySource
    private let files = FileManager.default
    /// Meetings this app is recording itself. Only used on the queue.
    private var recording = Set<UUID>()

    static var standardFolder: URL {
        VoiceBook.standardFile.deletingLastPathComponent().appendingPathComponent("Meetings", isDirectory: true)
    }

    init(folder: URL = Library.standardFolder, key: @escaping KeySource = KeyStore.shared.key) {
        self.folder = folder
        findKey = key
    }

    /// Needs no key.
    var count: Int { ids.count }

    private var ids: [UUID] {
        ((try? files.contentsOfDirectory(atPath: folder.path)) ?? []).compactMap {
            $0.hasSuffix(".meeting") ? UUID(uuidString: String($0.dropLast(8))) : nil
        }
    }

    private func file(_ id: UUID, _ kind: String) -> URL { folder.appendingPathComponent("\(id.uuidString).\(kind)") }

    private func write(_ plain: Data, _ id: UUID, _ kind: String) throws {
        guard let key = try findKey(true) else { throw Failure.keyRefused }
        // The name is authenticated too, so files cannot be swapped unnoticed.
        let box = try AES.GCM.seal(plain, using: key, authenticating: Data("\(id.uuidString).\(kind)".utf8))
        try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let url = file(id, kind)
        try box.combined!.write(to: url, options: .atomic)
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    private func read(_ id: UUID, _ kind: String) throws -> Data {
        guard let key = try findKey(false) else { throw Failure.unreadable }
        let box = try AES.GCM.SealedBox(combined: Data(contentsOf: file(id, kind)))
        return try AES.GCM.open(box, using: key, authenticating: Data("\(id.uuidString).\(kind)".utf8))
    }

    func save(_ record: Record) throws { try write(JSONEncoder().encode(record), record.id, "meeting") }
    /// The complete sound replaces the pieces kept during the meeting.
    func saveAudio(_ sound: Data, _ id: UUID) throws {
        try write(sound, id, "audio")
        for part in parts(id) { try? files.removeItem(at: file(id, part)) }
    }

    // MARK: Pieces kept while recording

    /// 30 seconds of 16 bit sound at 16 kHz.
    static let partLength = 30 * 16000

    func savePart(_ sound: Data, _ id: UUID, _ index: Int) throws {
        recording.insert(id)
        try write(sound, id, String(format: "part-%05d", index))
    }

    private func parts(_ id: UUID) -> [String] {
        ((try? files.contentsOfDirectory(atPath: folder.path)) ?? [])
            .filter { $0.hasPrefix(id.uuidString + ".part-") }.map { String($0.dropFirst(37)) }.sorted()
    }

    /// Meetings with pieces, listed at once instead of one by one.
    private var inPieces: Set<UUID> {
        Set(((try? files.contentsOfDirectory(atPath: folder.path)) ?? [])
            .filter { $0.contains(".part-") }.compactMap { UUID(uuidString: String($0.prefix(36))) })
    }

    /// Put together the sound of meetings that ended with a crash or a power
    /// cut. An unanswered keychain question can delay this until a new meeting
    /// is being recorded. That one is left alone. Whatever fails stays in pieces for
    /// the next call.
    func recover() throws -> Int {
        var recovered = 0
        for id in inPieces where !recording.contains(id) {
            let parts = parts(id)
            if hasAudio(id) {
                for part in parts { try? files.removeItem(at: file(id, part)) }
                continue
            }
            guard try findKey(false) != nil else { throw Failure.keyMissing }
            guard let sound = Recording() else { throw CocoaError(.fileWriteOutOfSpace) }
            var readable = false
            for part in parts {
                guard let index = Int(part.dropFirst(5)), (0..<100_000).contains(index) else { continue }
                // Silence stands in for a missing piece, so later times stay right.
                while sound.samples < index * Self.partLength {
                    let gap = min(Self.partLength, index * Self.partLength - sound.samples)
                    guard sound.append(Data(count: gap * 4)) else { throw CocoaError(.fileWriteOutOfSpace) }
                }
                if let raw = try? read(id, part) {
                    sound.append(raw: raw)
                    readable = true
                }
            }
            guard !sound.incomplete else { throw CocoaError(.fileWriteOutOfSpace) }
            // Pieces made with another key stay where they are.
            guard readable else { continue }
            let began = (try? files.attributesOfItem(atPath: file(id, parts[0]).path)[.creationDate] as? Date) ?? Date()
            var record = (try? JSONDecoder().decode(Record.self, from: read(id, "meeting")))
                ?? Record(id: id, started: began.addingTimeInterval(-30), length: 0, meeting: Meeting())
            record.length = max(record.length, sound.milliseconds)
            try save(record)
            try saveAudio(sound.m4a(), id)
            recovered += 1
        }
        return recovered
    }

    /// Whether this key opens at least one kept meeting.
    func opens(with key: SymmetricKey) -> Bool {
        ids.contains { id in
            guard let data = try? Data(contentsOf: file(id, "meeting")), let box = try? AES.GCM.SealedBox(combined: data) else { return false }
            return (try? AES.GCM.open(box, using: key, authenticating: Data("\(id.uuidString).meeting".utf8))) != nil
        }
    }
    func audio(_ id: UUID) throws -> Data { try read(id, "audio") }
    func hasAudio(_ id: UUID) -> Bool { files.fileExists(atPath: file(id, "audio").path) }

    /// Newest first. Entries that cannot be opened stay in the list.
    func list() throws -> [Entry] {
        let ids = ids
        guard !ids.isEmpty else { return [] }
        _ = try findKey(false)
        let inPieces = inPieces
        return ids.map { id in
            struct Version: Decodable { var version: Int? }
            let hasAudio = hasAudio(id), waiting = !hasAudio && inPieces.contains(id)
            guard let data = try? read(id, "meeting") else { return Entry(id: id, record: nil, hasAudio: hasAudio, waiting: waiting) }
            let newer = ((try? JSONDecoder().decode(Version.self, from: data))?.version ?? 1) > Record.current
            return Entry(id: id, record: newer ? nil : try? JSONDecoder().decode(Record.self, from: data), hasAudio: hasAudio, newer: newer, waiting: waiting)
        }.sorted { ($0.record?.started ?? .distantPast) > ($1.record?.started ?? .distantPast) }
    }

    func delete(_ id: UUID) throws {
        // The text goes last. A failure leaves an entry that can be deleted again.
        if hasAudio(id) { try files.removeItem(at: file(id, "audio")) }
        for part in parts(id) { try files.removeItem(at: file(id, part)) }
        try files.removeItem(at: file(id, "meeting"))
    }
}

typealias KeySource = (Bool) throws -> SymmetricKey?

/// Meetings and voices share one key. The keychain is asked only once. After a
/// refusal it is not asked again until the user retries, or every automatic save
/// would bring the question back in the middle of a meeting.
final class KeyStore {
    static let shared = KeyStore(mayCreate: { nothingSealed(in: Library.standardFolder, VoiceBook.standardFile) })

    /// A new key next to files made with a lost one would hide that the lost key can
    /// still be restored from a backup. Without a backup, the user deletes those files.
    static func nothingSealed(in meetings: URL, _ voices: URL) -> Bool {
        let first = (try? FileHandle(forReadingFrom: voices))?.readData(ofLength: 1)
        return Library(folder: meetings, key: { _ in nil }).count == 0 && (first?.isEmpty ?? true || first == Data("{".utf8))
    }

    private let lock = NSLock()
    private var known: SymmetricKey?
    private var refused = false
    private let find: KeySource
    private let mayCreate: () -> Bool

    init(mayCreate: @escaping () -> Bool = { true }, find: @escaping KeySource = { try Keychain.key(create: $0) }) {
        self.find = find
        self.mayCreate = mayCreate
    }

    func key(create: Bool) throws -> SymmetricKey? {
        try lock.withLock {
            if refused { throw Library.Failure.keyRefused }
            do {
                if known == nil { known = try find(create && mayCreate()) }
            } catch {
                refused = true
                throw error
            }
            if known == nil && create { throw Library.Failure.keyMissing }
            return known
        }
    }

    func restore(_ key: SymmetricKey) throws {
        try lock.withLock {
            try Keychain.replace(key)
            known = key
            refused = false
        }
    }

    /// The user wants to be asked again. Never waits on the main thread for a
    /// question that is still open.
    func retry() {
        guard lock.try() else { return }
        refused = false
        lock.unlock()
    }
}

/// The key lives in the login keychain, apart from the files it opens.
enum Keychain {
    static let service = "watson.sparrow.hopping"

    /// The key of version 0.9 is copied under the new name. The old one stays
    /// for the earlier version. A refusal throws, and never makes a second key.
    static func key(create: Bool) throws -> SymmetricKey? {
        if let key = try key(create: false, service: service) { return key }
        if let old = try key(create: false, service: Migration.oldIdentifier) {
            try add(old, service)
            return old
        }
        return create ? try key(create: true, service: service) : nil
    }

    static func replace(_ key: SymmetricKey) throws {
        let status = SecItemDelete(item(service) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw refusal("delete", status) }
        try add(key, service)
    }

    /// Declined, locked and damaged look the same on screen. The code tells them apart.
    private static func refusal(_ step: String, _ status: OSStatus) -> Library.Failure {
        Diagnostics.shared.note("keychain \(step): \(status)")
        return .keyRefused
    }

    private static func item(_ service: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "meetings-key-1"]
    }

    private static func add(_ key: SymmetricKey, _ service: String) throws {
        let status = SecItemAdd(item(service).merging([
            kSecAttrLabel: "\(AppName.display) meetings", kSecValueData: key.withUnsafeBytes { Data($0) }
        ]) { $1 } as CFDictionary, nil)
        guard status == errSecSuccess else { throw refusal("add", status) }
    }

    static func key(create: Bool, service: String) throws -> SymmetricKey? {
        func find() throws -> SymmetricKey? {
            var found: CFTypeRef?
            let status = SecItemCopyMatching(item(service).merging([kSecReturnData: true]) { $1 } as CFDictionary, &found)
            if status == errSecItemNotFound { return nil }
            guard status == errSecSuccess, let data = found as? Data, data.count == 32 else { throw refusal("read", status) }
            return SymmetricKey(data: data)
        }
        if let key = try find() { return key }
        guard create else { return nil }
        let key = SymmetricKey(size: .bits256)
        try add(key, service)
        return key
    }
}
