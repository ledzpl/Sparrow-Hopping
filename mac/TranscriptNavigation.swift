import Foundation

extension Meeting {
    /// Hit-test the two lanes separately. When two people speak at once,
    /// clicking the lower half of the strip can reach the overlapping remark.
    func remark(at ms: Int, lowerLane: Bool) -> Int? {
        var nearest: Int?
        var distance = Int.max
        for (index, row) in rows.enumerated() {
            let gap = max(row.start - ms, ms - row.end, 0)
            if gap < distance {
                nearest = index
                distance = gap
            }
            if gap == 0 && row.overlap == lowerLane { return index }
        }
        return nearest
    }

    func matches(for query: String) -> [Int] {
        let word = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty else { return [] }
        let isTime = word.first?.isNumber == true
        return rows.indices.filter { index in
            let row = rows[index]
            return row.text.localizedStandardContains(word)
                || name(row.speaker).localizedStandardContains(word)
                || (isTime && timestamp(row.start).contains(word))
        }
    }
}

/// One result per remark. The index is stable across changes to the draft text.
struct TranscriptFind {
    private(set) var matches: [Int] = []
    private(set) var position = 0
    var current: Int? { matches.indices.contains(position) ? matches[position] : nil }

    mutating func update(_ query: String, in meeting: Meeting, keepPosition: Bool) {
        let previous = keepPosition ? current : nil
        matches = meeting.matches(for: query)
        position = previous.flatMap { matches.firstIndex(of: $0) } ?? 0
    }

    mutating func step(back: Bool) {
        guard !matches.isEmpty else { return }
        position = (position + matches.count + (back ? -1 : 1)) % matches.count
    }
}
