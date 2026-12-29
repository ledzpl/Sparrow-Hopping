import CryptoKit
import Foundation
import Security

/// One meeting as it is kept. The title comes from the moment it started.
struct Record: Codable, Identifiable {
    var id: UUID
    var started: Date
    var length: Int
    var meeting: Meeting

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
    }

    enum Failure: Error { case keyRefused, unreadable }

    /// Saving, reading and the wait for a keychain answer all happen here in order.
    let queue = DispatchQueue(label: "meeting library", qos: .userInitiated)
    private let folder: URL
    /// Asked with true only when a first key may be made.
    private let findKey: KeySource
    private let files = FileManager.default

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
    func saveAudio(_ sound: Data, _ id: UUID) throws { try write(sound, id, "audio") }
    func audio(_ id: UUID) throws -> Data { try read(id, "audio") }
    func hasAudio(_ id: UUID) -> Bool { files.fileExists(atPath: file(id, "audio").path) }

    /// Newest first. Entries that cannot be opened stay in the list.
    func list() throws -> [Entry] {
        let ids = ids
        guard !ids.isEmpty else { return [] }
        _ = try findKey(false)
        return ids.map { id in
            let record = try? JSONDecoder().decode(Record.self, from: read(id, "meeting"))
            return Entry(id: id, record: record, hasAudio: hasAudio(id))
        }.sorted { ($0.record?.started ?? .distantPast) > ($1.record?.started ?? .distantPast) }
    }

    func delete(_ id: UUID) throws {
        // The text goes last. A failure leaves an entry that can be deleted again.
        if hasAudio(id) { try files.removeItem(at: file(id, "audio")) }
        try files.removeItem(at: file(id, "meeting"))
    }
}

typealias KeySource = (Bool) throws -> SymmetricKey?

/// Meetings and voices share one key. The keychain is asked only once. After a
/// refusal it is not asked again until the user retries, or every automatic save
/// would bring the question back in the middle of a meeting.
final class KeyStore {
    static let shared = KeyStore()
    private let lock = NSLock()
    private var known: SymmetricKey?
    private var refused = false
    private let find: KeySource

    init(find: @escaping KeySource = { try Keychain.key(create: $0) }) { self.find = find }

    func key(create: Bool) throws -> SymmetricKey? {
        try lock.withLock {
            if refused { throw Library.Failure.keyRefused }
            do {
                if known == nil { known = try find(create) }
            } catch {
                refused = true
                throw error
            }
            return known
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
    static func key(create: Bool) throws -> SymmetricKey? { try key(create: create, service: "local.hanjari.meeting") }

    static func key(create: Bool, service: String) throws -> SymmetricKey? {
        let item: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service,
                                     kSecAttrAccount: "meetings-key-1"]
        func find() throws -> SymmetricKey? {
            var found: CFTypeRef?
            let status = SecItemCopyMatching(item.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found)
            if status == errSecItemNotFound { return nil }
            guard status == errSecSuccess, let data = found as? Data, data.count == 32 else { throw Library.Failure.keyRefused }
            return SymmetricKey(data: data)
        }
        if let key = try find() { return key }
        guard create else { return nil }
        let key = SymmetricKey(size: .bits256)
        let status = SecItemAdd(item.merging([
            kSecAttrLabel: "\(AppName.display) meetings", kSecValueData: key.withUnsafeBytes { Data($0) }
        ]) { $1 } as CFDictionary, nil)
        if status == errSecDuplicateItem { return try find() }
        guard status == errSecSuccess else { throw Library.Failure.keyRefused }
        return key
    }
}
