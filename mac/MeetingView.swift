import AppKit
import SwiftUI

struct EditorChoice: Identifiable {
    var id = UUID()
    let uid: String
    var index: Int?
    var speech: Speech?
}

struct MeetingView: View {
    @ObservedObject var session: Session
    @ViewState private var editing: EditorChoice?
    @ViewState private var follow = true
    @ViewState private var target: Int?
    @ViewState private var jumps = 0
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                bar
                if session.meeting.rows.isEmpty {
                    welcome
                } else {
                    Flock(session: session, rename: { editing = EditorChoice(uid: $0) }, jump: { index in
                        follow = false
                        target = index
                        jumps += 1
                    })
                    VStack(spacing: 0) {
                        problem
                        conversation
                    }
                    .overlay(alignment: .bottom) {
                        // Text fades out before it passes under the dock.
                        LinearGradient(colors: [Color.canvas.opacity(0), Color.canvas], startPoint: .top, endPoint: .center)
                            .frame(height: 110).allowsHitTesting(false)
                    }
                    .modifier(Sheet())
                }
            }
            if session.phase != .idle { Dock(session: session, follow: $follow) }
        }
        .foregroundStyle(Color.ink).background(Sky())
        .sheet(item: $editing) { choice in Editor(session: session, choice: choice) }
        .onReceive(NotificationCenter.default.publisher(for: NSScrollView.didLiveScrollNotification)) { note in
            // Reading back stops following, and returning to the end resumes it.
            guard session.phase == .live, let view = note.object as? NSScrollView, let page = view.documentView,
                  page.frame.height > view.contentSize.height + 40 else { return }
            let shown = view.documentVisibleRect
            let below = page.isFlipped ? page.frame.height - shown.maxY : shown.minY
            follow = below < 120
        }
    }

    // MARK: Window bar

    var bar: some View {
        HStack(spacing: 4) {
            Text(title).font(.system(size: 13, weight: .semibold))
            LocalOnly().padding(.leading, 10)
            Spacer()
            if !session.meeting.rows.isEmpty {
                Button { session.copyText() } label: {
                    Label(session.copied ? L("복사됨", "Copied") : L("복사", "Copy"), systemImage: session.copied ? "checkmark" : "doc.on.doc")
                }.buttonStyle(Tool()).keyboardShortcut("c", modifiers: [.command, .shift]).help(L("전문 복사 ⇧⌘C", "Copy transcript ⇧⌘C"))
                if session.phase != .finished { Button { session.save() } label: {
                    Label(session.saved ? L("내보냄", "Exported") : L("TXT 내보내기", "Export TXT"),
                          systemImage: session.saved ? "checkmark" : "arrow.down.to.line")
                }.buttonStyle(Tool()).keyboardShortcut("s", modifiers: .command).help(L("전문을 TXT로 내보내기 ⌘S", "Export transcript as TXT ⌘S")) }
            }
            if session.phase == .idle {
                Button { session.showLibrary() } label: {
                    Label(session.kept > 0 ? L("회의록 \(session.kept)", "Meetings \(session.kept)") : L("회의록", "Meetings"), systemImage: "books.vertical")
                }.buttonStyle(Outline(strong: true)).keyboardShortcut("l", modifiers: .command).padding(.trailing, 4)
                    .help(L("저장된 회의록 보기 ⌘L", "Show kept meetings ⌘L"))
                Button { session.error = ""; session.phase = .setup } label: {
                    Label(L("설정", "Settings"), systemImage: "gearshape")
                }.buttonStyle(Tool()).keyboardShortcut(",", modifiers: .command)
                    .help(L("저장된 목소리 관리 및 내장 모델 점검 ⌘,", "Manage saved voices and check the built-in models ⌘,"))
            }
        }.padding(.leading, 84).padding(.trailing, 14).frame(height: 52)
    }

    var title: String {
        if session.trial { return L("마이크 시험", "Microphone Test") }
        switch session.phase {
        case .idle: return AppName.display
        case .example: return L("예시 회의", "Example Meeting")
        default: return session.phase == .finished ? session.title ?? L("회의 전문", "Meeting Transcript") : L("회의 전문", "Meeting Transcript")
        }
    }

    // MARK: Before the first words

    var welcome: some View {
        VStack(spacing: 0) {
            WaitingWire(names: session.book.enabled ? session.book.people.map(\.name) : [],
                        beat: session.phase == .live ? 1 : 0)
                .frame(maxWidth: .infinity).frame(minHeight: 178, maxHeight: session.error.isEmpty ? 290 : 178)
            VStack(spacing: 10) {
                problem
                Text(emptyTitle).font(.system(size: 30, weight: .bold)).multilineTextAlignment(.center)
                Text(emptyText).font(.system(size: 15)).multilineTextAlignment(.center).lineSpacing(5)
                    .foregroundStyle(Color.secondaryInk).fixedSize(horizontal: false, vertical: true)
                if session.phase == .idle {
                    Button { session.start() } label: { Label(L("회의 시작", "Start Meeting"), systemImage: "mic.fill") }
                        .buttonStyle(Action(large: true)).keyboardShortcut("r", modifiers: .command)
                        .help(L("회의 시작 ⌘R", "Start meeting ⌘R")).padding(.top, 14)
                    HStack(spacing: 4) {
                        Button(L("마이크 15초 시험", "Test Mic for 15 Seconds")) { session.start(trial: true) }.buttonStyle(Tool())
                        Button(L("예시 회의 보기", "See an Example")) { session.showExample() }.buttonStyle(Tool())
                    }
                    choices.padding(.top, 4)
                }
            }.padding(.horizontal, 40).padding(.top, 8).frame(maxWidth: .infinity)
            Spacer(minLength: 26)
            if session.phase == .idle {
                LocalPromise().frame(maxWidth: 820).padding(.horizontal, 32).padding(.bottom, 24)
            }
        }
        .background(alignment: .top) { SkyScene().padding(.top, -52) }
        .onAppear { session.refreshInputs() }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
            // Follows a microphone being plugged in or its volume being changed.
            if session.phase == .idle { session.refreshInputs() }
        }
    }

    var choices: some View {
        VStack(spacing: 7) {
            HStack(spacing: 18) {
                Picker(selection: $session.inputID) {
                    Text(L("시스템 설정: \(session.standardInputName)", "System: \(session.standardInputName)")).tag("")
                    ForEach(session.inputs) { Text($0.name).tag($0.id) }
                    if !session.inputID.isEmpty && !session.inputs.contains(where: { $0.id == session.inputID }) {
                        Text(L("연결되지 않은 마이크", "Disconnected microphone")).tag(session.inputID)
                    }
                } label: { Text(L("마이크", "Mic")) }
                    .pickerStyle(.menu).frame(maxWidth: 330).fixedSize(horizontal: true, vertical: false)
                Picker(L("최대 인원", "Max people"), selection: $session.limit) {
                    Text(L("자동", "Auto")).tag(0)
                    ForEach(2...16, id: \.self) { count in Text(L("\(count)명", "\(count)")).tag(count) }
                }.pickerStyle(.menu).fixedSize()
                    .help(L("참석 인원의 상한을 아는 경우에만 바꾸세요.", "Change this only if you know the most people who will attend."))
            }.font(.system(size: 13))
            if let advice = session.inputAdvice {
                Label(advice, systemImage: "exclamationmark.triangle").font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.caution).multilineTextAlignment(.center)
            }
        }
    }

    var emptyTitle: String {
        switch session.phase {
        case .live: return session.trial ? L("두 사람이 번갈아 이야기해 보세요", "Have two people take turns talking") : L("듣고 있습니다", "Listening")
        case .loading: return L("회의를 준비하고 있습니다", "Getting ready")
        case .finishing: return L("녹음이 끝났습니다", "Recording finished")
        case .finished: return L("인식된 발언이 없습니다", "No speech was recognized")
        default: return L("회의실 가운데에 마이크를 놓아 주세요", "Place the mic in the middle of the room")
        }
    }

    var emptyText: String {
        switch session.phase {
        case .live: return session.trial ? L("각자 한 문장씩 또렷하게 말씀해 주세요. 15초 후 녹음이 끝납니다.", "Each say one clear sentence in Korean. Recording ends after 15 seconds.") : L("말씀하시면 몇 초 뒤에 화자별 발언이 표시됩니다.", "What each person says in Korean appears a few seconds later.")
        case .loading, .finishing: return session.status
        case .finished: return L("시스템 설정에서 마이크와 입력 음량을 확인해 주세요.", "Check the microphone and input volume in System Settings.")
        default: return L("참석자에게 녹음 사실을 알리고 시작하세요. 한국어 발언을 화자별로 기록합니다.",
                          "Let everyone know you are recording. Korean speech is transcribed by speaker.")
        }
    }

    @ViewBuilder var problem: some View {
        if !session.error.isEmpty {
            HStack(spacing: 12) {
                AlertLine(text: session.error)
                if session.keeping == .failed {
                    Button(L("다시 저장", "Save Again")) { session.keepAgain() }.buttonStyle(Outline())
                }
                if session.permissionMissing {
                    Button(L("마이크 설정 열기", "Open Microphone Settings")) {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
                    }.buttonStyle(Outline())
                }
            }.padding(.horizontal, 32).padding(.vertical, 12)
        }
    }

    // MARK: Transcript

    var conversation: some View {
        // Capture a single value for the indices and rows. A delayed SwiftUI
        // layout pass can outlive the hypothesis it is rendering.
        let snapshot = session.meeting
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(snapshot.rows.indices, id: \.self) { index in
                        let row = snapshot.rows[index]
                        SpeechLine(row: row, name: snapshot.name(row.speaker),
                                   continues: index > 0 && snapshot.rows[index - 1].speaker == row.speaker,
                                   marked: target == index, heard: session.playingRow == index,
                                   canEdit: [.finished, .example].contains(session.phase),
                                   play: session.phase == .finished && session.hasRecording ? { session.play(from: row.start) } : nil,
                                   rename: { editing = EditorChoice(uid: row.speaker) },
                                   correct: { editing = EditorChoice(uid: row.speaker, index: index, speech: row) })
                            .id(index)
                    }
                    Color.clear.frame(height: 112).id("latest")
                }.frame(maxWidth: 760).padding(.horizontal, 32).padding(.top, 10).frame(maxWidth: .infinity)
            }
            .onChange(of: session.through, initial: true) { _, _ in
                if follow && session.phase == .live { proxy.scrollTo("latest", anchor: .bottom) }
            }
            .onChange(of: follow) { _, active in
                if active {
                    target = nil
                    proxy.scrollTo("latest", anchor: .bottom)
                }
            }
            .onChange(of: session.playingRow) { _, row in
                guard let row else { return }
                withAnimation(still ? nil : .easeInOut(duration: 0.35)) { proxy.scrollTo(row, anchor: UnitPoint(x: 0.5, y: 0.35)) }
            }
            .onChange(of: jumps) { _, _ in
                if let index = target { proxy.scrollTo(index, anchor: .center) }
            }
        }
    }
}

/// Everyone in the meeting on one wire, above a map of who spoke when.
struct Flock: View {
    @ObservedObject var session: Session
    let rename: (String) -> Void
    let jump: (Int) -> Void

    var body: some View {
        let meeting = session.meeting
        let people = meeting.participants
        // The analysis trails the microphone, so this is the latest known speaker.
        // During playback it is whoever is heard.
        let heard = session.playingRow.flatMap { meeting.rows.indices.contains($0) ? meeting.rows[$0] : nil }
        let latest = session.phase == .live ? meeting.rows.last?.speaker : heard?.speaker
        let share = meeting.speakingShare
        VStack(spacing: 14) {
            GeometryReader { area in
                let width = max(104, min(150, area.size.width / CGFloat(max(people.count, 1))))
                ZStack(alignment: .top) {
                    PenWire().offset(y: 72)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 0) {
                            ForEach(Array(people.enumerated()), id: \.element) { i, uid in
                                Perch(uid: uid, name: meeting.name(uid), automatic: session.isRecognized(uid),
                                      singing: uid == latest, share: share[uid] ?? 0,
                                      beat: session.phase == .live ? meeting.lastSpoke(uid) : uid == heard?.speaker ? heard?.start ?? 0 : 0,
                                      facingLeft: i == people.count - 1 && i > 0) { rename(uid) }
                                    .frame(width: width)
                            }
                        }.frame(minWidth: area.size.width)
                    }.scrollClipDisabled().scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                }
            }.frame(height: 124)
            Ribbon(rows: meeting.rows, length: max(session.through, meeting.rows.last?.end ?? 1), jump: jump)
                .overlay { if session.phase == .finished { Playhead(player: session.player) } }
                .frame(maxWidth: 736).padding(.horizontal, 44)
        }.padding(.bottom, 14)
    }
}

/// Where playback is on the ribbon. Drawn apart, four times a second.
private struct Playhead: View {
    @ObservedObject var player: Player
    var body: some View {
        GeometryReader { area in
            if player.length > 0 {
                Capsule().fill(Color.ink).frame(width: 3, height: 24)
                    .position(x: area.size.width * min(1, player.time / player.length), y: area.size.height / 2)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct Perch: View {
    let uid: String
    let name: String
    let automatic: Bool
    let singing: Bool
    let share: Double
    let beat: Int
    let facingLeft: Bool
    let action: () -> Void
    @ViewState private var hovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Hop(beat: beat) {
                    Sparrow(color: .speaker(uid), size: 64, singing: singing, happy: hovered,
                            facingLeft: facingLeft, alive: true)
                }.padding(.top, 14)
                HStack(spacing: 5) {
                    Text(name).font(.system(size: 13, weight: .semibold)).lineLimit(1).underline(hovered)
                    if automatic { Tag(text: L("자동", "Auto")) }
                }.padding(.top, 9).padding(.horizontal, 6)
                Text("\(Int((share * 100).rounded()))%").font(.system(size: 11)).monospacedDigit()
                    .foregroundStyle(Color.secondaryInk).padding(.top, 1)
            }.frame(maxWidth: .infinity).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hovered = $0 }
            .help(automatic ? L("저장된 목소리와 비슷해 자동으로 붙인 이름입니다. 눌러서 확인하거나 고치세요.", "Named automatically because it sounds like a saved voice. Click to confirm or change it.")
                            : L("\(name) 이름 변경. 숫자는 전체 발언 시간 중 비율입니다.", "Rename \(name). The number is their share of all speaking time."))
            .accessibilityLabel(name + (automatic ? L(", 자동으로 붙인 이름", ", named automatically") : "")
                                + L(", 발언 비율 ", ", share of speaking time ") + "\(Int((share * 100).rounded()))%")
            .accessibilityHint(L("이름을 바꿉니다", "Changes the name"))
    }
}

/// The whole meeting in one strip. Overlapping speech takes the lower half.
struct Ribbon: View {
    let rows: [Speech]
    let length: Int
    var height: CGFloat = 14
    let jump: (Int) -> Void

    var body: some View {
        GeometryReader { area in
            Canvas { context, size in
                let scale = size.width / CGFloat(max(length, 1))
                for row in rows {
                    let x = CGFloat(row.start) * scale
                    let w = max(2, CGFloat(row.end - row.start) * scale - 1)
                    let y = row.overlap ? size.height / 2 : 0
                    context.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: size.height - y), cornerRadius: 2),
                                 with: .color(.speaker(row.speaker)))
                }
            }
            .background(Color.ink.opacity(0.09), in: RoundedRectangle(cornerRadius: 3))
            .contentShape(Rectangle())
            .onTapGesture { point in
                let time = Int(point.x / max(area.size.width, 1) * CGFloat(length))
                let distance = { (row: Speech) in max(row.start - time, time - row.end, 0) }
                if let i = rows.indices.min(by: { distance(rows[$0]) < distance(rows[$1]) }) { jump(i) }
            }
        }.frame(height: height).help(L("누가 언제 말했는지 보여 줍니다. 누르면 그 발언으로 이동합니다.", "Shows who spoke when. Click to jump to that remark."))
            .accessibilityHidden(true)
    }
}

/// Small drawings beside a name. Two bubbles for people talking at once, and a
/// bubble that is still being written for a draft.
struct Sign: View {
    enum Kind { case overlap, draft }
    let kind: Kind

    private static func bubble(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, tailLeft: Bool) -> Path {
        Path { p in
            let r = h * 0.46, tail = tailLeft ? x + w * 0.3 : x + w * 0.7, lean: CGFloat = tailLeft ? -3 : 3
            p.move(to: CGPoint(x: x + r, y: y))
            p.addLine(to: CGPoint(x: x + w - r, y: y))
            p.addQuadCurve(to: CGPoint(x: x + w, y: y + h / 2), control: CGPoint(x: x + w, y: y))
            p.addQuadCurve(to: CGPoint(x: x + w - r, y: y + h), control: CGPoint(x: x + w, y: y + h))
            p.addLine(to: CGPoint(x: tail + 2.4, y: y + h))
            p.addLine(to: CGPoint(x: tail + lean, y: y + h + 4))
            p.addLine(to: CGPoint(x: tail - 2.4, y: y + h))
            p.addLine(to: CGPoint(x: x + r, y: y + h))
            p.addQuadCurve(to: CGPoint(x: x, y: y + h / 2), control: CGPoint(x: x, y: y + h))
            p.addQuadCurve(to: CGPoint(x: x + r, y: y), control: CGPoint(x: x, y: y))
            p.closeSubpath()
        }
    }

    var body: some View {
        Canvas { context, _ in
            func draw(_ path: Path, _ color: Color, _ seed: CGFloat) {
                context.fill(Pen.shape(path, seed: seed, tremor: 0.2), with: .color(.canvas))
                context.fill(Pen.shape(path, seed: seed, tremor: 0.2), with: .color(color.opacity(0.16)))
                context.fill(Pen.line(path, width: 1.5, seed: seed, tremor: 0.2), with: .color(color))
            }
            switch kind {
            case .overlap:
                draw(Self.bubble(1.5, 1.5, 17, 10, tailLeft: true), .caution, 1)
                draw(Self.bubble(11.5, 5.5, 17, 10, tailLeft: false), .caution, 4)
            case .draft:
                draw(Self.bubble(1.5, 2.5, 22, 12, tailLeft: true), .secondaryInk, 2)
                for i in 0..<3 {
                    let dot = CGRect(x: 6.6 + CGFloat(i) * 4.6, y: 7.2, width: 2.6, height: 2.6)
                    context.fill(Path(ellipseIn: dot), with: .color(.secondaryInk))
                }
            }
        }.frame(width: kind == .overlap ? 30 : 25, height: 20)
            .alignmentGuide(.firstTextBaseline) { $0.height - 5 }.contentShape(Rectangle())
            .accessibilityElement().accessibilityLabel(kind == .overlap ? L("겹침", "Overlap") : L("잠정", "Draft"))
    }
}

struct SpeechLine: View {
    let row: Speech
    let name: String
    let continues: Bool
    let marked: Bool
    var heard = false
    var canEdit: Bool
    var play: (() -> Void)?
    let rename: () -> Void
    let correct: () -> Void
    @ViewState private var hovered = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 18) {
            Button { play?() } label: {
                Text(timestamp(row.start)).font(.system(size: 12)).monospacedDigit()
                    .foregroundStyle(hovered && play != nil ? Color.leaf : Color.secondaryInk)
                    .underline(hovered && play != nil).frame(width: 58, alignment: .leading)
            }.buttonStyle(.plain).allowsHitTesting(play != nil).help(play == nil ? "" : L("여기부터 재생", "Play from here"))
            VStack(alignment: .leading, spacing: 5) {
                if !continues || row.overlap || row.pending {
                    HStack(spacing: 8) {
                        if !continues {
                            Button(action: rename) {
                                Text(name).font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(row.speaker == "unknown" ? Color.secondaryInk : Color.speaker(row.speaker))
                            }.buttonStyle(.plain).disabled(row.speaker == "unknown").help(L("화자 이름 변경", "Rename Speaker"))
                        }
                        if row.overlap {
                            Sign(kind: .overlap)
                                .help(L("겹침: 여러 사람이 동시에 말해 내용이나 화자가 부정확할 수 있습니다.", "Overlap: several people spoke at once, so the words or speaker may be wrong."))
                        }
                        if row.pending { Sign(kind: .draft).help(L("잠정: 분석 중이라 바뀔 수 있습니다.", "Draft: still being analyzed and may change.")) }
                    }
                }
                Text(row.text).font(.system(size: 17)).lineSpacing(6).textSelection(.enabled)
                    .foregroundStyle(row.pending ? Color.secondaryInk : Color.ink)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            if canEdit {
                Button(action: correct) { Image(systemName: "pencil").frame(width: 28, height: 28).contentShape(Rectangle()) }
                    .buttonStyle(.plain).foregroundStyle(Color.secondaryInk).opacity(hovered ? 1 : 0.4)
                    .help(L("이 발언 수정", "Edit this remark")).accessibilityLabel(L("\(name) 발언 수정", "Edit remark by \(name)"))
            }
        }
        .padding(.top, continues ? 5 : 17).padding(.bottom, 5).padding(.horizontal, 12)
        .background(heard ? Color.speaker(row.speaker).opacity(0.10) : marked ? Color.raised : .clear,
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle()).onHover { hovered = $0 }
    }
}
