import Foundation

/// Version 0.9 kept its files outside the sandbox. They are copied once and the
/// originals stay, so the earlier version still works. Everything is already
/// encrypted, so files are copied as they are.
enum Migration {
    static let oldIdentifier = "local.hanjari.meeting"
    private static let mark = ".copied-from-0.9"

    /// In the sandbox the usual functions answer with the container instead.
    static var oldFolder: URL? {
        guard let home = getpwuid(getuid())?.pointee.pw_dir else { return nil }
        return URL(fileURLWithPath: String(cString: home), isDirectory: true)
            .appendingPathComponent("Library/Application Support/Sparrow Hopping", isDirectory: true)
    }

    /// Returns the number of files copied. If it throws, the next launch goes on.
    @discardableResult
    static func copy(from old: URL, to new: URL) throws -> Int {
        let files = FileManager.default
        guard old.standardizedFileURL != new.standardizedFileURL else { return 0 }
        let mark = new.appendingPathComponent(Self.mark)
        guard !files.fileExists(atPath: mark.path) else { return 0 }
        let private_: [FileAttributeKey: Any] = [.posixPermissions: 0o700]
        try files.createDirectory(at: new.appendingPathComponent("Meetings"), withIntermediateDirectories: true, attributes: private_)
        var names: [String] = []
        if files.fileExists(atPath: old.appendingPathComponent("voices.json").path) { names.append("voices.json") }
        let meetings = old.appendingPathComponent("Meetings")
        if files.fileExists(atPath: meetings.path) {
            names += try files.contentsOfDirectory(atPath: meetings.path)
                .filter { $0.hasSuffix(".meeting") || $0.hasSuffix(".audio") }.map { "Meetings/" + $0 }
        }
        var copied = 0
        for name in names {
            let source = old.appendingPathComponent(name), target = new.appendingPathComponent(name)
            guard !files.fileExists(atPath: target.path) else { continue }
            let part = target.appendingPathExtension("copying")
            try? files.removeItem(at: part)
            try files.copyItem(at: source, to: part)
            guard files.contentsEqual(atPath: source.path, andPath: part.path) else { throw CocoaError(.fileReadCorruptFile) }
            try files.moveItem(at: part, to: target)
            copied += 1
        }
        try Data().write(to: mark)
        return copied
    }

    static func preferences(from old: UserDefaults? = UserDefaults(suiteName: oldIdentifier), to new: UserDefaults = .standard) {
        for key in ["input", "transcriptReadingSize"] where new.object(forKey: key) == nil {
            if let value = old?.object(forKey: key) { new.set(value, forKey: key) }
        }
    }

    /// Version 0.9 only heard Korean, so its meetings go on in Korean.
    static func keepKorean(copied: Int, in store: UserDefaults = .standard) {
        guard copied > 0, store.object(forKey: SpeechLanguage.key) == nil else { return }
        store.set("ko", forKey: SpeechLanguage.key)
    }
}
