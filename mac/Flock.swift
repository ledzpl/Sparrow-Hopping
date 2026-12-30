import SwiftUI

/// The same wire as the start screen. Names, scarves and the time map all
/// refer to the same speaker ID, even after someone has been renamed.
struct Flock: View {
    @ObservedObject var session: Session
    let selected: Int?
    let matches: [Int]
    let folded: Bool
    @Binding var hovered: String?
    let rename: (String) -> Void
    let jump: (Int) -> Void
    @ViewState private var first: String?
    @Environment(\.windowLayout) private var layout
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let meeting = session.meeting
        let people = meeting.participants
        let heard = session.playingRow.flatMap { meeting.rows.indices.contains($0) ? meeting.rows[$0] : nil }
        let latest = session.phase == .live ? meeting.rows.last.flatMap { session.through - $0.end < 4_000 ? $0.speaker : nil } : heard?.speaker
        let size: CGFloat = layout.short ? 50 : 72
        let share = meeting.speakingShare
        VStack(spacing: 4) {
            if !folded && !people.isEmpty {
                GeometryReader { area in
                    let minimum: CGFloat = 138
                    let crowded = CGFloat(people.count) * minimum > area.size.width
                    let space = max(1, area.size.width - (crowded ? 96 : 0))
                    let count = min(people.count, max(1, Int(space / minimum)))
                    let width = min(182, space / CGFloat(count))
                    ZStack(alignment: .top) {
                        PenWire().offset(y: size - 2)
                        HStack(spacing: 4) {
                            if crowded { more(people, page: count, back: true) }
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 0) {
                                    ForEach(Array(people.enumerated()), id: \.element) { i, uid in
                                        Perch(uid: uid, number: meeting.number(uid), name: meeting.name(uid), automatic: session.isRecognized(uid),
                                              singing: uid == latest, share: share[uid] ?? 0,
                                              beat: session.phase == .live ? meeting.lastSpoke(uid) : uid == heard?.speaker ? heard?.start ?? 0 : 0,
                                              facingLeft: i >= (people.count + 1) / 2, size: size, hovered: hovered == uid) { rename(uid) }
                                            .frame(width: width).id(uid)
                                            .onHover { over in
                                                if over { hovered = uid } else if hovered == uid { hovered = nil }
                                            }
                                    }
                                }.scrollTargetLayout().padding(.top, 20)
                            }
                            .padding(.top, -20)
                            .frame(width: width * CGFloat(count))
                            .scrollPosition(id: $first, anchor: .leading)
                            .scrollTargetBehavior(.viewAligned)
                            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                            if crowded { more(people, page: count, back: false) }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }.frame(height: size + 41)
            } else if !folded {
                // Unattributed words still have timestamps and a working map.
                Label(L("화자 미확인", "Unknown speaker"), systemImage: "person.crop.circle.badge.questionmark")
                    .font(.system(size: 14, weight: .medium)).frame(height: 56)
            }
            Ribbon(meeting: meeting, length: max(1, session.through, meeting.rows.last?.end ?? 0),
                   player: session.player, cursor: selected, matches: matches, highlighted: hovered, jump: jump)
                .frame(maxWidth: 852).padding(.horizontal, layout.narrow ? 26 : 46)
        }
        .padding(.top, folded ? 4 : 0).padding(.bottom, 6)
        .frame(maxWidth: .infinity)
        .background(alignment: .top) {
            if folded {
                LinearGradient(colors: [.raised, .canvas], startPoint: .top, endPoint: .bottom)
                    .padding(.top, -windowBarHeight).allowsHitTesting(false)
            } else {
                Sky(compact: true).padding(.top, -windowBarHeight)
            }
        }
    }

    private func more(_ people: [String], page: Int, back: Bool) -> some View {
        let index = first.flatMap { people.firstIndex(of: $0) } ?? 0
        let last = max(0, people.count - page)
        return Button {
            let target = min(last, max(0, index + (back ? -page : page)))
            withAnimation(still ? nil : .easeInOut(duration: 0.22)) { first = people[target] }
        } label: {
            Image(systemName: back ? "chevron.left" : "chevron.right")
        }
        .buttonStyle(BarButton(iconOnly: true)).disabled(back ? index == 0 : index >= last)
        .accessibilityLabel(back ? L("이전 화자 보기", "Previous speakers") : L("다음 화자 보기", "More speakers"))
    }
}

private struct Perch: View {
    let uid: String
    let number: Int?
    let name: String
    let automatic: Bool
    let singing: Bool
    let share: Double
    let beat: Int
    let facingLeft: Bool
    let size: CGFloat
    let hovered: Bool
    let action: () -> Void
    @Environment(\.accessibilityDifferentiateWithoutColor) private var distinguish

    private var percent: String { "\(Int((share * 100).rounded()))%" }

    private var hint: String {
        if automatic {
            return L("저장된 목소리와 비슷해 자동으로 붙인 이름입니다. 눌러서 확인하거나 고치세요.", "Named automatically because it sounds like a saved voice. Click to confirm or change it.")
        }
        return L("\(name) 이름 변경 · 발언 시간 \(percent)", "Rename \(name) · \(percent) of speaking time")
    }

    private var spoken: String {
        let how = automatic ? L(", 자동으로 붙인 이름", ", named automatically") : ""
        let part = L(", 발언 비율 ", ", share of speaking time ")
        return "\(name)\(how)\(part)\(percent)"
    }

    var body: some View {
        let color = Color.speaker(uid)
        Button(action: action) {
            VStack(spacing: 6) {
                Hop(beat: beat, rise: size * 0.16) {
                    Sparrow(color: .speaker(uid, scarf: true), size: size, singing: singing,
                            happy: hovered, facingLeft: facingLeft, alive: true)
                }.padding(.top, 4)
                HStack(spacing: 5) {
                    if distinguish, let number {
                        Text("\(number)").font(.display(11)).monospacedDigit().foregroundStyle(color)
                            .frame(width: 18, height: 18).background(color.opacity(0.12), in: Circle())
                    } else if singing || hovered {
                        Image(systemName: hovered ? "pencil" : "waveform")
                            .font(.system(size: 12, weight: .bold)).foregroundStyle(color)
                    } else {
                        Circle().fill(Color.speaker(uid, scarf: true)).frame(width: 7, height: 7)
                    }
                    Text(name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        .foregroundStyle((hovered || singing) ? color : Color.ink)
                    if automatic {
                        Tag(text: L("자동", "Auto"), color: .leaf)
                    }
                    Text(percent).font(.display(12, weight: .medium)).monospacedDigit().fixedSize()
                        .foregroundStyle(Color.secondaryInk)
                }
                .padding(.horizontal, automatic ? 6 : 10).frame(height: 28)
                .background(color.opacity(singing || hovered ? 0.08 : 0), in: Capsule())
                .background(Color.panel.opacity(singing || hovered ? 0.94 : 0.52), in: Capsule())
                .overlay(Capsule().strokeBorder(color.opacity(singing || hovered ? 0.30 : 0)))
            }.frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(hint)
        .accessibilityLabel(spoken)
        .accessibilityHint(L("이름을 바꿉니다", "Changes the name"))
    }
}

/// A cheap, noninteractive version of the time map also appears in the library.
struct SpeechStrip: View {
    let rows: [Speech]
    let length: Int
    var height: CGFloat = 11
    var highlighted: String?
    @Environment(\.accessibilityDifferentiateWithoutColor) private var distinguish

    var body: some View {
        Canvas { context, size in
            let scale = size.width / CGFloat(max(length, 1))
            for row in rows {
                let x = CGFloat(row.start) * scale
                let w = max(1, CGFloat(row.end - row.start) * scale - (height > 6 ? 2 : 1))
                let y = row.overlap ? size.height / 2 : 0
                let rect = CGRect(x: x, y: y, width: w, height: size.height - y)
                let area = Path(roundedRect: rect, cornerRadius: min(3, w / 2))
                let accent = Color.speaker(row.speaker, scarf: true)
                let visible = highlighted == nil || row.speaker == highlighted
                context.fill(area, with: .color(accent.opacity(visible ? 1 : 0.28)))
                if row.speaker == highlighted {
                    context.stroke(area, with: .color(.speaker(row.speaker)), lineWidth: 2)
                }
                if distinguish, w >= 10, let id = Int(row.speaker.dropFirst()), id > 0 {
                    var stripes = Path()
                    let slope = CGFloat(((id - 1) / 4) % 4) - 1.5
                    for i in stride(from: x + 3, to: x + w - 2, by: CGFloat(4 + (id - 1) % 4 * 2)) {
                        stripes.move(to: .init(x: i - slope, y: y))
                        stripes.addLine(to: .init(x: i + slope, y: size.height))
                    }
                    context.stroke(stripes, with: .color(.ink.opacity(0.62)), lineWidth: 1.5)
                }
            }
        }
        .frame(height: height).background(Color.ink.opacity(0.065)).clipShape(RoundedRectangle(cornerRadius: height / 3))
        .accessibilityHidden(true)
    }
}

private struct Ribbon: View {
    let meeting: Meeting
    let length: Int
    let player: Player
    let cursor: Int?
    let matches: [Int]
    let highlighted: String?
    let jump: (Int) -> Void
    @ViewState private var hover: CGPoint?
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 13) {
            Text(length < 3_600_000 ? "00:00" : "00:00:00")
            GeometryReader { area in
                let width = max(area.size.width, 1)
                SpeechStrip(rows: meeting.rows, length: length, highlighted: highlighted)
                    .frame(maxHeight: .infinity)
                    .overlay { bookmarks }
                    .overlay { Playhead(player: player, duration: Double(length) / 1_000) }
                    .overlay {
                        if let hover, let index = index(at: hover, width: width) {
                            detail(index: index, x: hover.x, width: width)
                        } else if focused, let cursor, meeting.rows.indices.contains(cursor) {
                            detail(index: cursor, x: CGFloat(meeting.rows[cursor].start) / CGFloat(length) * width, width: width)
                        }
                    }
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let point): hover = point
                        case .ended: hover = nil
                        }
                    }
                    .onTapGesture { point in
                        if let index = index(at: point, width: width) {
                            jump(index)
                        }
                    }
            }
            Text(length < 3_600_000 ? String(timestamp(length).suffix(5)) : timestamp(length))
        }
        .font(.display(12, weight: .medium)).monospacedDigit().foregroundStyle(Color.secondaryInk)
        .frame(height: 28).focusable().focused($focused)
        .onMoveCommand { direction in
            if direction == .left || direction == .right { move(direction == .left ? -1 : 1) }
        }
        .help(L("발언을 가리켜 화자와 시각을 확인하고 누르면 해당 발언으로 이동합니다.", "Point to see who spoke and when. Click to jump to that remark."))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("발언 시간대", "Speaker timeline"))
        .accessibilityValue(voiceOverValue)
        .accessibilityAdjustableAction { direction in move(direction == .increment ? 1 : -1) }
    }

    /// Echo the selected remark on the timeline. Keep adjacent search marks
    /// apart even if many matches are only a few seconds apart.
    @ViewBuilder private var bookmarks: some View {
        if cursor != nil || !matches.isEmpty {
            Canvas { context, size in
                func center(_ index: Int) -> CGFloat {
                    let row = meeting.rows[index]
                    let time = (Double(row.start) + Double(row.end)) / 2
                    return max(3, min(size.width - 3, time / Double(length) * size.width))
                }
                let y = size.height / 2 + 9.5
                let selected = cursor.flatMap { meeting.rows.indices.contains($0) ? center($0) : nil }
                var previous: CGFloat = -7
                for index in matches where meeting.rows.indices.contains(index) {
                    let x = center(index)
                    guard x - previous > 6, abs((selected ?? -7) - x) > 7 else { continue }
                    let dot = CGRect(x: x - 1.75, y: y - 1.75, width: 3.5, height: 3.5)
                    context.fill(Path(ellipseIn: dot), with: .color(.secondaryInk))
                    previous = x
                }
                if let x = selected {
                    var pointer = Path()
                    pointer.move(to: .init(x: x, y: y - 3.5))
                    pointer.addLine(to: .init(x: x + 4, y: y + 2))
                    pointer.addLine(to: .init(x: x - 4, y: y + 2))
                    pointer.closeSubpath()
                    context.fill(pointer, with: .color(.ink))
                }
            }.allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    private var voiceOverValue: String {
        guard let cursor, meeting.rows.indices.contains(cursor) else {
            return L("발언 \(meeting.rows.count)개", "\(meeting.rows.count) remarks")
        }
        let row = meeting.rows[cursor]
        return "\(timestamp(row.start))  \(meeting.name(row.speaker))  \(row.text)"
    }

    private func index(at point: CGPoint, width: CGFloat) -> Int? {
        meeting.remark(at: Int(point.x / width * CGFloat(length)), lowerLane: point.y >= 14)
    }

    private func move(_ step: Int) {
        guard !meeting.rows.isEmpty else { return }
        let next = min(meeting.rows.count - 1, max(0, (cursor ?? (step > 0 ? -1 : meeting.rows.count)) + step))
        jump(next)
    }

    private func detail(index: Int, x: CGFloat, width: CGFloat) -> some View {
        let row = meeting.rows[index]
        return ZStack {
            Capsule().fill(Color.ink).frame(width: 2, height: 17).position(x: x, y: 14)
            HStack(spacing: 7) {
                Circle().fill(Color.speaker(row.speaker, scarf: true)).frame(width: 8, height: 8)
                Text(meeting.name(row.speaker)).lineLimit(1)
                Text(timestamp(row.start)).fixedSize()
            }.foregroundStyle(Color.canvas).padding(.horizontal, 11).frame(height: 27)
                .background(Color.ink, in: Capsule()).frame(maxWidth: 200)
                .position(x: min(width - 100, max(100, x)), y: -12)
        }.allowsHitTesting(false)
    }
}

/// Drawn apart, four times a second during playback.
private struct Playhead: View {
    @ObservedObject var player: Player
    let duration: Double
    var body: some View {
        GeometryReader { area in
            if player.length > 0 || player.time > 0 {
                Capsule().fill(Color.ink).frame(width: 3, height: 19)
                    .padding(1.5).background(Color.canvas, in: Capsule())
                    .position(x: area.size.width * min(1, player.time / duration), y: area.size.height / 2)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
