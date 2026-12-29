import Foundation

struct Speech: Codable, Identifiable, Equatable {
    var start: Int
    var end: Int
    var speaker: String
    var text: String
    var overlap = false
    var pending = false

    var id: String { "\(start)-\(end)-\(speaker)" }
}

extension Speech {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(start: try values.decode(Int.self, forKey: .start), end: try values.decode(Int.self, forKey: .end),
                  speaker: try values.decode(String.self, forKey: .speaker), text: try values.decode(String.self, forKey: .text),
                  overlap: try values.decodeIfPresent(Bool.self, forKey: .overlap) ?? false,
                  pending: try values.decodeIfPresent(Bool.self, forKey: .pending) ?? false)
    }
}

struct Report: Decodable {
    let event: String
    var rows: [Speech]?
    var through: Int?
    var message: String?
    var voices: [String: Voice]?
}

func timestamp(_ ms: Int) -> String {
    let sec = max(ms, 0) / 1000
    return String(format: "%02d:%02d:%02d", sec / 3600, sec / 60 % 60, sec % 60)
}

struct Meeting: Codable, Equatable {
    var rows: [Speech] = []
    var names: [String: String] = [:]
    /// Names suggested by a stored voice. A typed name always wins.
    var recognized: [String: String] = [:]
    /// The number shown for each speaker once the text is complete. Live numbers are
    /// never reused, so four people can end as speakers 3 to 6. Their ids stay, because
    /// colors, names and voices belong to them. Nil in meetings of earlier versions.
    var numbers: [String: Int]?

    var participants: [String] {
        var seen = Set<String>()
        return rows.compactMap { row in
            guard row.speaker != "unknown", seen.insert(row.speaker).inserted else { return nil }
            return row.speaker
        }
    }

    /// Part of all attributed speech, from 0 to 1.
    var speakingShare: [String: Double] {
        var time: [String: Int] = [:]
        for row in rows where row.speaker != "unknown" { time[row.speaker, default: 0] += max(0, row.end - row.start) }
        let total = Double(max(1, time.values.reduce(0, +)))
        return time.mapValues { Double($0) / total }
    }

    func lastSpoke(_ speaker: String) -> Int {
        rows.last { $0.speaker == speaker }?.end ?? 0
    }

    func number(_ speaker: String) -> Int? { numbers?[speaker] ?? Int(speaker.dropFirst()) }

    func name(_ speaker: String) -> String {
        if let name = names[speaker] ?? recognized[speaker] { return name }
        guard let number = number(speaker) else { return L("화자 미확인", "Unknown speaker") }
        return L("화자 \(number)", "Speaker \(number)")
    }

    /// The text no longer changes by itself. People count from 1 in the order they
    /// first spoke, and someone added later gets the next number.
    mutating func complete() {
        for i in rows.indices { rows[i].pending = false }
        var given = numbers ?? [:]
        for id in participants where given[id] == nil { given[id] = (given.values.max() ?? 0) + 1 }
        numbers = given
    }

    static func singleLine(_ raw: String) -> String {
        raw.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    mutating func rename(_ id: String, _ newName: String) {
        let clean = Self.singleLine(newName)
        names[id] = clean.isEmpty ? nil : String(clean.prefix(32))
    }

    var plainText: String {
        rows.map { "[\(timestamp($0.start))] \(name($0.speaker))  \(Self.singleLine($0.text))" }
            .joined(separator: "\n") + (rows.isEmpty ? "" : "\n")
    }
}
