import CryptoKit
import Foundation

/// The engine's description of one meeting-only speaker.
struct Voice: Codable, Equatable {
    var vector: [Float]
    var ms: Int
}

struct VoiceSample: Codable, Equatable {
    /// Meeting and speaker. A better vector from the same meeting replaces this one.
    var key: String
    var vector: [Float]
    var date: Date
}

struct KnownVoice: Codable, Equatable, Identifiable {
    var name: String
    var samples: [VoiceSample]
    var id: String { name }
}

/// Names and voice vectors kept between meetings on this Mac. Never holds audio or text.
struct VoiceBook {
    /// Speech needed before a vector is stored or compared.
    static let minimumSpeech = 3000
    /// With one table microphone in one room, 0.50 gave 8 to 13 % of people who were
    /// not stored the name of someone else, and 0.60 about 1 %. The same person
    /// measured 0.49 to 0.86 in another room, so some only get a suggested name.
    static let threshold: Float = 0.60
    /// Below the threshold a name is only offered, never shown by itself.
    static let hint: Float = 0.38
    /// Lead over the next person. Similar voices stay unnamed instead of guessed.
    static let margin: Float = 0.12
    /// Keeps a shown name from flickering while the live vector moves.
    static let hold: Float = 0.06
    static let maxSamples = 8

    private struct Contents: Codable {
        var model = "wespeaker-community-1"
        /// Voice traits identify a person, so keeping them is a choice, not a default.
        var enabled = false
        var people: [KnownVoice] = []
    }

    /// Comes before the encrypted part, and never looks like the older format.
    private static let mark = Data("SHV1".utf8)

    /// Until the file is read. Nothing can be remembered, so nothing can be lost.
    static var waiting: VoiceBook {
        var book = VoiceBook()
        book.locked = true
        return book
    }

    static var standardFile: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Sparrow Hopping", isDirectory: true)
            .appendingPathComponent("voices.json")
    }

    private var contents = Contents()
    private let file: URL?
    private let key: KeySource?
    /// The keychain did not give out the key. Nothing is read or changed.
    private(set) var locked = false
    /// An unreadable file is left untouched until the user deletes all voices.
    private(set) var damaged = false
    private(set) var saveFailed = false
    /// A newer vector of a voice that is already stored waits for `flush`.
    private var waiting = false

    var enabled: Bool { contents.enabled && !damaged && !locked }
    var people: [KnownVoice] { contents.people }

    /// Without a file, voices last only as long as this value.
    /// With a key, the file is encrypted. An older readable file is converted.
    init(file: URL? = nil, key: KeySource? = nil) {
        self.file = file
        self.key = key
        guard let file, FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            var data = try Data(contentsOf: file)
            let sealed = data.first != UInt8(ascii: "{")
            if sealed, let key {
                do {
                    guard let key = try key(false) else { throw CocoaError(.fileReadCorruptFile) }
                    data = try AES.GCM.open(AES.GCM.SealedBox(combined: data.dropFirst(Self.mark.count)), using: key,
                                            authenticating: Self.mark)
                } catch Library.Failure.keyRefused {
                    locked = true
                    return
                }
            }
            let read = try JSONDecoder().decode(Contents.self, from: data)
            guard read.model == contents.model else { throw CocoaError(.fileReadCorruptFile) }
            contents = read
            if !sealed && key != nil { save() }
        } catch {
            damaged = true
        }
    }

    mutating func setEnabled(_ on: Bool) {
        guard !damaged, !locked, contents.enabled != on else { return }
        contents.enabled = on
        save()
    }

    /// Store one sample per meeting speaker, under exactly one name. During a
    /// meeting the vector improves every few seconds. Only new facts go to disk
    /// at once.
    mutating func remember(_ name: String, key: String, voice: Voice) {
        guard enabled, !name.isEmpty, voice.ms >= Self.minimumSpeech,
              let vector = Self.unit(voice.vector) else { return }
        let before = contents.people.map { $0.samples.map(\.key) }
        drop(key: key, except: name)
        let sample = VoiceSample(key: key, vector: vector, date: Date())
        if let i = contents.people.firstIndex(where: { $0.name == name }) {
            if let j = contents.people[i].samples.firstIndex(where: { $0.key == key }) {
                if contents.people[i].samples[j].vector == vector { return }
                contents.people[i].samples[j] = sample
                waiting = true
            } else {
                contents.people[i].samples.append(sample)
                contents.people[i].samples = Array(contents.people[i].samples.suffix(Self.maxSamples))
            }
        } else {
            contents.people.append(KnownVoice(name: name, samples: [sample]))
        }
        if contents.people.map({ $0.samples.map(\.key) }) != before { save() }
    }

    func holds(key: String) -> Bool {
        contents.people.contains { $0.samples.contains { $0.key == key } }
    }

    /// The stored person a voice resembles most, leaving out some names.
    func closest(_ voice: Voice, except names: Set<String> = []) -> (name: String, score: Float)? {
        guard enabled, voice.ms >= Self.minimumSpeech, let vector = Self.unit(voice.vector) else { return nil }
        return contents.people.filter { !names.contains($0.name) }.map { person in
            (name: person.name, score: person.samples.map { Self.dot(vector, $0.vector) }.max() ?? -1)
        }.max { $0.score < $1.score }
    }

    /// Write vectors that improved since the last save.
    mutating func flush() {
        if waiting { save() }
    }

    /// Withdraw what one meeting speaker contributed.
    mutating func forget(key: String) {
        let before = contents.people
        drop(key: key, except: nil)
        if contents.people != before { save() }
    }

    mutating func remove(_ name: String) {
        guard !damaged, !locked else { return }
        contents.people.removeAll { $0.name == name }
        save()
    }

    mutating func removeAll() {
        guard !locked else { return }
        if damaged, let file {
            // Start over without a file. One made with a lost key cannot be replaced: as
            // long as it is there, no new key is made. See `KeyStore.nothingSealed`.
            try? FileManager.default.removeItem(at: file)
            saveFailed = FileManager.default.fileExists(atPath: file.path)
            guard !saveFailed else { return }
            damaged = false
            contents = Contents()
            return
        }
        contents.people = []
        save()
    }

    private mutating func drop(key: String, except name: String?) {
        for i in contents.people.indices where contents.people[i].name != name {
            contents.people[i].samples.removeAll { $0.key == key }
        }
        contents.people.removeAll { $0.samples.isEmpty }
    }

    /// One-to-one names for speakers that clearly resemble a stored voice.
    func recognize(_ voices: [String: Voice], taken: Set<String>, current: [String: String]) -> [String: String] {
        guard enabled else { return [:] }
        var pairs: [(score: Float, uid: String, name: String)] = []
        for (uid, voice) in voices where voice.ms >= Self.minimumSpeech {
            guard let vector = Self.unit(voice.vector) else { continue }
            let ranked = contents.people.map { person in
                (name: person.name, score: person.samples.map { Self.dot(vector, $0.vector) }.max() ?? -1)
            }.sorted { $0.score > $1.score }
            // Compare with everyone, also people already named in this meeting.
            guard let best = ranked.first, !taken.contains(best.name) else { continue }
            let slack = current[uid] == best.name ? Self.hold : 0
            let next = ranked.dropFirst().first?.score ?? -1
            if best.score >= Self.threshold - slack, best.score - next >= Self.margin - slack {
                pairs.append((best.score, uid, best.name))
            }
        }
        var result: [String: String] = [:]
        var used = Set<String>()
        for pair in pairs.sorted(by: { ($0.score, $1.uid) > ($1.score, $0.uid) }) where used.insert(pair.name).inserted {
            result[pair.uid] = pair.name
        }
        return result
    }

    static func unit(_ v: [Float]) -> [Float]? {
        let length = dot(v, v).squareRoot()
        guard length.isFinite, length > 0 else { return nil }
        return v.map { $0 / length }
    }

    static func dot(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count else { return -1 }
        return zip(a, b).reduce(0) { $0 + $1.0 * $1.1 }
    }

    private mutating func save() {
        guard let file, !damaged, !locked else { return }
        do {
            let files = FileManager.default
            try files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
                                      attributes: [.posixPermissions: 0o700])
            var data = try JSONEncoder().encode(contents)
            if let key {
                guard let key = try key(true) else { throw Library.Failure.keyRefused }
                data = try Self.mark + AES.GCM.seal(data, using: key, authenticating: Self.mark).combined!
            }
            try data.write(to: file, options: .atomic)
            try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            saveFailed = false
            waiting = false
        } catch {
            saveFailed = true
        }
    }
}
