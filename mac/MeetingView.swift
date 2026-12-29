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
    @ViewState private var searching = false
    @FocusState private var searchFocused: Bool
    @ViewState private var query = ""
    @ViewState private var find = TranscriptFind()
    @AppStorage(ReadingSize.key) private var readingSize = ReadingSize.standard
    @Environment(\.windowLayout) private var layout
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        VStack(spacing: 0) {
            bar.zIndex(1)
            if session.meeting.rows.isEmpty {
                Welcome(session: session).transition(.opacity)
            } else {
                Flock(session: session, selected: target, matches: find.matches,
                      rename: { editing = EditorChoice(uid: $0) }, jump: jump)
                    .transition(.opacity.combined(with: .offset(y: -8)))
                if searching {
                    TranscriptFindBar(query: $query, find: find, step: stepMatch, close: closeSearch,
                                      focused: $searchFocused)
                }
                MeetingProblem(session: session)
                conversation.transition(.opacity.combined(with: .offset(y: 12)))
            }
            // Reserve the dock's real height, including longer localized messages.
            if session.phase != .idle { Dock(session: session, follow: $follow) }
        }
        .foregroundStyle(Color.ink).background(Color.canvas)
        .animation(still ? nil : .easeOut(duration: 0.22), value: session.meeting.rows.isEmpty)
        .sheet(item: $editing) { choice in Editor(session: session, choice: choice) }
        .onReceive(NotificationCenter.default.publisher(for: AppMenu.find)) { notification in
            guard !session.meeting.rows.isEmpty, editing == nil,
                  let request = notification.object as? AppMenu.Find else { return }
            if request == .show || !searching {
                searching = true
                searchFocused = true
            } else {
                stepMatch(request == .previous)
            }
        }
        .onChange(of: query) { _, word in
            find.update(word, in: session.meeting, keepPosition: false)
            target = nil
            if let current = find.current { jump(current) }
        }
        .onChange(of: session.meeting) { _, meeting in
            if let target, !meeting.rows.indices.contains(target) { self.target = nil }
            guard searching else { return }
            if meeting.rows.isEmpty { return closeSearch() }
            let previous = find.current
            find.update(query, in: meeting, keepPosition: true)
            if let current = find.current, previous != current { jump(current) }
            if find.current == nil { target = nil }
        }
        .onChange(of: session.phase) { _, phase in
            if phase == .idle {
                closeSearch()
                follow = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSScrollView.didLiveScrollNotification)) { note in
            guard session.phase == .live, !searching, editing == nil,
                  let view = note.object as? NSScrollView, let page = view.documentView,
                  page.frame.height > view.contentSize.height + 1 else { return }
            let shown = view.documentVisibleRect
            let below = page.isFlipped ? page.frame.height - shown.maxY : shown.minY
            follow = below < 36
        }
    }

    private func jump(_ index: Int) {
        follow = false
        target = index
        jumps += 1
    }

    private func stepMatch(_ back: Bool) {
        find.step(back: back)
        if let current = find.current { jump(current) }
    }

    private func closeSearch() {
        searchFocused = false
        searching = false
        target = nil
        query = ""
    }

    // MARK: Window bar

    var bar: some View {
        WindowBar(title: title, privacy: session.phase != .idle) {
            if session.phase == .idle {
                Button { session.showLibrary() } label: {
                    Label(session.kept > 0 ? L("회의록 \(session.kept)", "Meetings \(session.kept)") : L("회의록", "Meetings"), systemImage: "books.vertical")
                }.buttonStyle(BarButton())
                    .help(L("저장된 회의록 보기 ⌘L", "Show kept meetings ⌘L"))
                Button { session.error = ""; session.phase = .setup } label: {
                    Label(L("설정", "Settings"), systemImage: "gearshape").labelStyle(.iconOnly)
                }.buttonStyle(BarButton(iconOnly: true))
                    .help(L("저장된 목소리 관리 및 내장 모델 점검 ⌘,", "Manage saved voices and check the built-in models ⌘,"))
            } else if !session.meeting.rows.isEmpty {
                Button {
                    if searching { closeSearch() } else { searching = true }
                } label: {
                    Label(L("전문 검색", "Find in transcript"), systemImage: "magnifyingglass").labelStyle(.iconOnly)
                }.buttonStyle(BarButton(selected: searching, iconOnly: true))
                    .help(L("전문 검색 ⌘F", "Find in transcript ⌘F"))
                ReadingSizeMenu()
                Button { session.copyText() } label: {
                    Label(session.copied ? L("복사됨", "Copied") : L("복사", "Copy"), systemImage: session.copied ? "checkmark" : "doc.on.doc")
                }.buttonStyle(BarButton(iconOnly: layout.narrow)).help(L("전문 복사 ⇧⌘C", "Copy transcript ⇧⌘C"))
                if session.phase != .finished {
                    Button { session.save() } label: {
                        Label(session.saved ? L("내보냄", "Exported") : L("TXT 내보내기", "Export TXT"),
                              systemImage: session.saved ? "checkmark" : "square.and.arrow.up")
                    }.buttonStyle(BarButton(iconOnly: layout.narrow))
                        .help(L("전문을 TXT로 내보내기 ⌘S", "Export transcript as TXT ⌘S"))
                }
            }
            if session.phase == .finished && (session.hasRecording || !session.meeting.rows.isEmpty) {
                ExportMenu(session: session)
            }
        }
    }

    var title: String {
        if session.trial { return L("마이크 시험", "Microphone Test") }
        switch session.phase {
        case .idle: return AppName.display
        case .example: return L("예시 회의", "Example Meeting")
        default: return session.phase == .finished ? session.title ?? L("회의 전문", "Meeting Transcript") : L("회의 전문", "Meeting Transcript")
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
                                   marked: target == index || (session.phase == .live && follow && index == snapshot.rows.count - 1), heard: session.playingRow == index,
                                   size: readingSize, query: query,
                                   canEdit: [.finished, .example].contains(session.phase),
                                   play: session.phase == .finished && session.hasRecording ? { session.play(from: row.start) } : nil,
                                   rename: { editing = EditorChoice(uid: row.speaker) },
                                   correct: { editing = EditorChoice(uid: row.speaker, index: index, speech: row) })
                            .id(index)
                    }
                    Color.clear.frame(height: 12).id("latest")
                }.frame(maxWidth: 866).padding(.horizontal, layout.narrow ? 12 : 32).padding(.top, 5).frame(maxWidth: .infinity)
            }
            .onChange(of: session.through, initial: true) { _, _ in
                if follow && session.phase == .live { proxy.scrollTo("latest", anchor: .bottom) }
            }
            .onChange(of: follow) { _, active in
                if active {
                    if searching { closeSearch() }
                    target = nil
                    proxy.scrollTo("latest", anchor: .bottom)
                }
            }
            .onChange(of: session.playingRow) { _, row in
                guard let row, !searching else { return }
                withAnimation(still ? nil : .easeInOut(duration: 0.35)) { proxy.scrollTo(row, anchor: UnitPoint(x: 0.5, y: 0.35)) }
            }
            .onChange(of: jumps) { _, _ in
                if let index = target, snapshot.rows.indices.contains(index) { proxy.scrollTo(index, anchor: .center) }
            }
        }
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

struct MeetingProblem: View {
    @ObservedObject var session: Session
    @ViewBuilder var body: some View {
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

}
