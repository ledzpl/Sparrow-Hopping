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

    func name(_ speaker: String) -> String {
        if let name = names[speaker] ?? recognized[speaker] { return name }
        guard speaker != "unknown" else { return L("화자 미확인", "Unknown speaker") }
        return L("화자 ", "Speaker ") + speaker.dropFirst()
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

    static var sample: Meeting { Meeting(rows: [
        Speech(start: 1000, end: 6000, speaker: "s1", text: L("오늘은 전시회 첫날에 누가 어떤 일을 맡을지 정하면 좋겠어요.", "Today let's decide who does what on the first day of the exhibition.")),
        Speech(start: 7200, end: 12700, speaker: "s2", text: L("입구 안내는 제가 할게요. 오시는 분들 이름표도 미리 준비해 둘게요.", "I'll greet people at the entrance. I'll get the name tags ready too.")),
        Speech(start: 13100, end: 16300, speaker: "s3", text: L("포스터는 어디에 붙일까요? 엘리베이터 옆은 어때요?", "Where should the posters go? How about next to the elevator?")),
        Speech(start: 16500, end: 21900, speaker: "s1", text: L("좋아요. 입구에서 바로 보이는 쪽에도 한 장 더 붙여 주세요.", "Sounds good. Please put one more where people see it from the entrance.")),
        Speech(start: 21500, end: 24800, speaker: "s3", text: L("네, 그럼 두 장 인쇄해 갈게요.", "Okay, I'll print two and bring them."), overlap: true),
        Speech(start: 25000, end: 29200, speaker: "s2", text: L("저희는 당일에 몇 시까지 모이면 될까요?", "What time should we all be there that day?")),
        Speech(start: 29700, end: 33200, speaker: "s1", text: L("아홉 시에 입구에서 만나요. 같이 한 바퀴 돌아보죠.", "Let's meet at the entrance at nine and walk through it together."))
    ], names: ["s1": L("김민서", "Minseo"), "s2": L("이준호", "Junho"), "s3": L("박지윤", "Jiyoon")]) }
}
