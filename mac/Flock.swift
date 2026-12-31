import SwiftUI

/// The same wire as the start screen. Names, scarves and the time map all
/// refer to the same speaker ID, even after someone has been renamed.
struct Flock: View {
    @ObservedObject var session: Session
    let selected: Int?
    let pointed: Int?
    let matches: [Int]
    let folded: Bool
    @Binding var hovered: String?
    let rename: (String) -> Void
    let jump: (Int) -> Void
    @ViewState private var first: String?
    @ViewState private var cheer = 0
    @ViewState private var waving = false
    @Environment(\.windowLayout) private var layout
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.onScreen) private var onScreen

    var body: some View {
        let meeting = session.meeting
        let people = meeting.participants
        let heard = session.playingRow.flatMap { meeting.rows.indices.contains($0) ? meeting.rows[$0] : nil }
        let latest = session.phase == .live ? meeting.rows.last.flatMap { session.through - $0.end < 4_000 ? $0.speaker : nil } : heard?.speaker
        let linked = (pointed ?? selected).flatMap { meeting.rows.indices.contains($0) ? meeting.rows[$0].speaker : nil }
        let size: CGFloat = layout.short ? 52 : 76
        let share = meeting.speakingShare
        VStack(spacing: 4) {
            if !folded && !people.isEmpty {
                GeometryReader { area in
                    let minimum: CGFloat = 148
                    let crowded = CGFloat(people.count) * minimum > area.size.width
                    let space = max(1, area.size.width - (crowded ? 96 : 0))
                    let count = min(people.count, max(1, Int(space / minimum)))
                    let width = min(192, space / CGFloat(count))
                    ZStack(alignment: .top) {
                        PenWire().offset(y: size - 2)
                        HStack(spacing: 4) {
                            if crowded { more(people, page: count, back: true) }
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 0) {
                                    ForEach(Array(people.enumerated()), id: \.element) { i, uid in
                                        Perch(uid: uid, number: meeting.number(uid), name: meeting.name(uid), automatic: session.isRecognized(uid),
                                              singing: uid == latest, share: share[uid] ?? 0,
                                              beat: cheer + (session.phase == .live ? meeting.lastSpoke(uid) : uid == heard?.speaker ? heard?.start ?? 0 : 0),
                                              delay: waving ? Double(min(i, 7)) * 0.07 : 0,
                                              facingLeft: i >= (people.count + 1) / 2, size: size,
                                              hovered: hovered == uid, linked: uid == linked) { rename(uid) }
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
                            .onChange(of: selected ?? session.playingRow, initial: true) { _, index in
                                reveal(index, in: people, page: count)
                            }
                            .onChange(of: count) { _, page in
                                reveal(selected ?? session.playingRow, in: people, page: page)
                            }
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
                   player: session.player, cursor: selected, pointed: pointed, matches: matches, highlighted: hovered,
                   folded: folded, jump: jump)
                .frame(maxWidth: 856).padding(.horizontal, layout.narrow ? 24 : 46)
        }
        .padding(.top, folded ? 4 : 0).padding(.bottom, 5)
        .frame(maxWidth: .infinity)
        .background(alignment: .top) {
            if folded {
                LinearGradient(colors: [.raised, .canvas], startPoint: .top, endPoint: .bottom)
                    .padding(.top, -windowBarHeight).allowsHitTesting(false)
            } else {
                Sky(style: .ribbon, date: session.opened ? session.started : nil)
                    .padding(.top, -windowBarHeight)
            }
        }
        .onAppear { if session.phase == .finished { greet() } }
        .onChange(of: session.phase) { _, phase in if phase == .finished { greet() } }
    }

    /// A search result or a jump through the meeting can select someone
    /// beyond the visible wire. Simply moving the pointer never turns a page.
    private func reveal(_ row: Int?, in people: [String], page: Int) {
        guard people.count > page, let row, session.meeting.rows.indices.contains(row),
              let index = people.firstIndex(of: session.meeting.rows[row].speaker) else { return }
        let start = first.flatMap { people.firstIndex(of: $0) } ?? 0
        guard !(start..<(start + page)).contains(index) else { return }
        let target = min(people.count - page, max(0, index - page / 2))
        withAnimation(still || !onScreen ? nil : .easeInOut(duration: 0.22)) {
            first = people[target]
        }
    }

    /// Everyone hops once along the wire when a meeting is complete, or opened again.
    private func greet() {
        guard onScreen, !still else { return }
        waving = true
        cheer += 1
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            waving = false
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
    let delay: TimeInterval
    let facingLeft: Bool
    let size: CGFloat
    let hovered: Bool
    let linked: Bool
    let action: () -> Void
    @ViewState private var hops = 0
    @Environment(\.accessibilityDifferentiateWithoutColor) private var distinguish
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.onScreen) private var onScreen
    @Environment(\.watched) private var watched
    @Environment(\.colorSchemeContrast) private var contrast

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
        let accent = singing ? Color.panel : color
        let selected = linked || hovered
        Button(action: action) {
            VStack(spacing: 7) {
                Hop(beat: hops, rise: size * 0.16, delay: delay) {
                    Sparrow(color: .speaker(uid, scarf: true), size: size, singing: singing,
                            happy: hovered, facingLeft: facingLeft, alive: true)
                }.padding(.top, 4)
                HStack(spacing: 6) {
                    if distinguish, let number {
                        Text("\(number)").font(.display(11)).monospacedDigit().foregroundStyle(accent)
                            .frame(width: 18, height: 18).background(accent.opacity(0.12), in: Circle())
                    } else if singing || hovered {
                        Image(systemName: hovered ? "pencil" : "waveform")
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(accent)
                            .symbolEffect(.variableColor.iterative, options: .repeating, isActive: singing && !hovered && !still && watched)
                            .frame(width: 16, height: 16)
                    } else {
                        Circle().stroke(color.opacity(0.17), lineWidth: 2.5)
                            .overlay {
                                Circle().trim(from: 0, to: share)
                                    .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                                    .animation(still || !onScreen ? nil : .smooth(duration: 0.35), value: share)
                            }
                            .frame(width: 12, height: 12).padding(2)
                    }
                    Text(name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        .foregroundStyle(singing || selected ? accent : Color.ink)
                    if automatic {
                        Tag(text: L("자동", "Auto"), color: singing ? accent : .leaf)
                    }
                    Text(percent).font(.display(12, weight: .medium)).monospacedDigit().fixedSize()
                        .foregroundStyle(singing ? accent : Color.secondaryInk)
                        .contentTransition(.numericText(value: share))
                        .animation(still || !onScreen ? nil : .snappy(duration: 0.3), value: percent)
                }
                .padding(.horizontal, automatic ? 6 : 12).frame(height: 29)
                .background {
                    let shape = Capsule(style: .circular)
                    shape.fill(singing ? color : selected ? Color.panel : Color.clear)
                        .overlay(shape.fill(color.opacity(!singing && selected ? 0.075 : 0)))
                        .overlay(shape.strokeBorder(color.opacity(contrast == .increased || selected ? 0.85 : 0)))
                }
                .animation(still || !onScreen ? nil : .easeOut(duration: 0.16), value: selected)
                .animation(still || !onScreen ? nil : .smooth(duration: 0.18), value: singing)
            }.frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // A hop drawn for a window nobody sees keeps the processor busy for nothing, and much
        // of a meeting is spent behind other windows. Uncovering the window starts none.
        .onChange(of: beat) { _, _ in
            if onScreen { hops += 1 }
        }
        .help(hint)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(linked ? .isSelected : [])
        .accessibilityHint(L("이름을 바꿉니다", "Changes the name"))
    }
}

/// Duration is encoded by width. The thin line continues through pauses,
/// and interruptions have their own lower lane, even on small meeting covers.
struct SpeechStrip: View {
    let rows: [Speech]
    let length: Int
    var height: CGFloat = 11
    var highlighted: String?
    var pointed: Int?
    @Environment(\.accessibilityDifferentiateWithoutColor) private var distinguish
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Canvas { context, size in
            let scale = size.width / CGFloat(max(length, 1))
            let detailed = height > 6
            let rail = CGRect(x: 0, y: size.height / 2 - 1, width: size.width, height: 2)
            context.fill(Path(roundedRect: rail, cornerRadius: 1), with: .color(.ink.opacity(contrast == .increased ? 0.50 : 0.13)))
            for (index, row) in rows.enumerated() {
                let x = CGFloat(row.start) * scale
                let width = max(1, CGFloat(row.end - row.start) * scale - (detailed ? 2 : 1))
                let emphasized = index == pointed || row.speaker == highlighted
                let muted = (pointed != nil || highlighted != nil) && !emphasized
                let inset: CGFloat = detailed && !emphasized ? 1.5 : 0
                let y = row.overlap ? size.height / 2 : inset
                let rect = CGRect(x: x, y: y, width: width, height: size.height - y - inset)
                let area = Path(roundedRect: rect, cornerRadius: min(rect.height / 2, width / 2))
                let ink = Color.speaker(row.speaker)
                let accent = Color.speaker(row.speaker, scarf: true)
                if row.overlap && detailed {
                    context.stroke(area, with: .color(.canvas), lineWidth: 2)
                }
                let fill = contrast == .increased ? ink : accent
                context.fill(area, with: .color(fill.opacity(muted ? 0.32 : 1)))
                if emphasized {
                    context.stroke(area, with: .color(ink), lineWidth: 1.5)
                }
                if distinguish, width >= 10, let id = Int(row.speaker.dropFirst()), id > 0 {
                    var stripes = Path()
                    let slope = CGFloat(((id - 1) / 4) % 4) - 1.5
                    for i in stride(from: x + 3, to: x + width - 2, by: CGFloat(4 + (id - 1) % 4 * 2)) {
                        stripes.move(to: .init(x: i - slope, y: y))
                        stripes.addLine(to: .init(x: i + slope, y: rect.maxY))
                    }
                    context.stroke(stripes, with: .color(.canvas.opacity(0.80)), lineWidth: 1.5)
                }
            }
        }
        .frame(height: height).clipped().accessibilityHidden(true)
    }
}

private struct Ribbon: View {
    let meeting: Meeting
    let length: Int
    let player: Player
    let cursor: Int?
    let pointed: Int?
    let matches: [Int]
    let highlighted: String?
    let folded: Bool
    let jump: (Int) -> Void
    @ViewState private var hover: CGPoint?
    @GestureState private var scrub: CGPoint?
    @ViewState private var keyboardPreview: Int?
    @ViewState private var scrubbed = 0
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 13) {
            Text(length < 3_600_000 ? "00:00" : "00:00:00")
            GeometryReader { area in
                let width = max(area.size.width, 1)
                SpeechStrip(rows: meeting.rows, length: length, highlighted: highlighted, pointed: pointed)
                    .frame(maxHeight: .infinity)
                    .overlay { bookmarks }
                    .overlay { Playhead(player: player, duration: Double(length) / 1_000) }
                    .overlay {
                        if let point = scrub ?? hover, let index = index(at: point, width: width) {
                            detail(index: index, x: point.x, width: width)
                        } else if let index = keyboardPreview, cursor == index, meeting.rows.indices.contains(index) {
                            detail(index: index, x: CGFloat(meeting.rows[index].start) / CGFloat(length) * width, width: width)
                        }
                    }
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let point):
                            keyboardPreview = nil
                            hover = point
                        case .ended: hover = nil
                        }
                    }
                    // Click to go to a remark, or keep the button down and run along the meeting.
                    .gesture(DragGesture(minimumDistance: 0).updating($scrub) { drag, point, _ in
                        // The preview follows the drag, and goes when it ends or is called off.
                        point = drag.translation == .zero ? nil : CGPoint(x: min(width, max(0, drag.location.x)), y: drag.location.y)
                    }.onChanged { drag in
                        let point = CGPoint(x: min(width, max(0, drag.location.x)), y: drag.location.y)
                        keyboardPreview = nil
                        hover = nil
                        if let index = index(at: point, width: width), index != cursor || drag.translation == .zero {
                            scrubbed += 1
                            jump(index)
                        }
                    })
                    .sensoryFeedback(.alignment, trigger: scrubbed)
            }
            Text(length < 3_600_000 ? String(timestamp(length).suffix(5)) : timestamp(length))
        }
        .font(.display(12, weight: .medium)).monospacedDigit().foregroundStyle(Color.secondaryInk)
        .frame(height: 28).focusable().focused($focused)
        .onMoveCommand { direction in
            if direction == .left || direction == .right { move(direction == .left ? -1 : 1) }
        }
        .onChange(of: focused) { _, focused in
            if !focused { keyboardPreview = nil }
        }
        .task(id: keyboardPreview) {
            // A keyboard selection persists, but its preview must clear the search bar.
            guard keyboardPreview != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { keyboardPreview = nil }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("발언 시간대", "Speaker timeline"))
        .accessibilityValue(voiceOverValue)
        .accessibilityHint(L("이전 또는 다음 발언으로 이동합니다.", "Moves to the previous or next remark."))
        .accessibilityAdjustableAction { direction in move(direction == .increment ? 1 : -1) }
    }

    /// Echo the selected remark on the timeline. Keep adjacent search marks
    /// apart even if many matches are only a few seconds apart.
    @ViewBuilder private var bookmarks: some View {
        if cursor != nil || !matches.isEmpty || pointed != nil {
            Canvas { context, size in
                func center(_ index: Int) -> CGFloat {
                    let row = meeting.rows[index]
                    let time = (Double(row.start) + Double(row.end)) / 2
                    return max(3, min(size.width - 3, time / Double(length) * size.width))
                }
                let y = size.height / 2 + 9
                let selected = cursor.flatMap { meeting.rows.indices.contains($0) ? center($0) : nil }
                if let pointed, meeting.rows.indices.contains(pointed) {
                    // Drawn separately so even a subpixel turn in a long meeting is easy to locate.
                    let mark = CGRect(x: center(pointed) - 3, y: 0, width: 6, height: 6)
                    context.fill(Path(ellipseIn: mark), with: .color(.speaker(meeting.rows[pointed].speaker)))
                }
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
        hover = nil
        keyboardPreview = next
        jump(next)
    }

    /// Stay clear of the title bar when the birds are hidden.
    private func detail(index: Int, x: CGFloat, width: CGFloat) -> some View {
        let row = meeting.rows[index]
        let cardWidth = min(252, width)
        let middle = min(width - cardWidth / 2, max(cardWidth / 2, x))
        return ZStack {
            Capsule().fill(Color.ink).frame(width: 2, height: 17).position(x: x, y: 14)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Circle().fill(Color.speaker(row.speaker, scarf: true)).frame(width: 8, height: 8)
                    Text(meeting.name(row.speaker)).fontWeight(.semibold).lineLimit(1)
                    Spacer(minLength: 3)
                    Text(timestamp(row.start)).fixedSize().foregroundStyle(Color.secondaryInk)
                }
                Text(row.text).lineLimit(1).font(.system(size: 13))
            }
            .foregroundStyle(Color.ink).padding(.horizontal, 13).frame(width: cardWidth, height: 58)
            .modifier(Surface(radius: 14))
            .shadow(color: .black.opacity(0.10), radius: 9, y: 3)
            .position(x: middle, y: folded ? 59 : -31)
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
