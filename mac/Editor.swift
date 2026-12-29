import SwiftUI

struct Editor: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: Session
    let choice: EditorChoice
    @ViewState private var name: String
    @ViewState private var uid: String
    @ViewState private var phrase: String
    @ViewState private var remember: Bool

    init(session: Session, choice: EditorChoice) {
        self.session = session
        self.choice = choice
        _uid = ViewState(initialValue: choice.uid)
        _name = ViewState(initialValue: choice.index == nil ? (session.meeting.names[choice.uid] ?? session.meeting.recognized[choice.uid] ?? "") : "")
        _phrase = ViewState(initialValue: choice.speech?.text ?? "")
        _remember = ViewState(initialValue: session.willRemember(choice.uid))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            if let original = choice.speech {
                HStack(spacing: 14) {
                    Text(L("발언 수정", "Edit Remark")).font(.system(size: 20, weight: .semibold))
                    Text(timestamp(original.start)).monospacedDigit()
                        .foregroundStyle(Color.secondaryInk)
                }
                Picker(L("화자", "Speaker"), selection: $uid) {
                    ForEach(session.meeting.participants, id: \.self) { id in
                        Text(session.meeting.name(id)).tag(id)
                    }
                    Text(L("화자 미확인", "Unknown speaker")).tag("unknown")
                    Divider()
                    Text(L("새 화자 추가…", "Add New Speaker…")).tag("new")
                }
                if uid == "new" {
                    nameField
                    if session.book.enabled && session.phase != .example && !session.opened {
                        Text(L("여기서 추가한 이름은 목소리를 저장하지 않습니다.", "The voice is not saved for a name added here."))
                            .font(.system(size: 12)).foregroundStyle(Color.secondaryInk)
                    }
                }
                TextEditor(text: $phrase).font(.system(size: 15)).lineSpacing(4)
                    .scrollContentBackground(.hidden).padding(8).frame(height: 125)
                    .background(Color.raised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text(L("이 발언 한 건에만 적용됩니다.", "Applies to this remark only.")).foregroundStyle(Color.secondaryInk)
            } else {
                Text(L("화자 이름 변경", "Rename Speaker")).font(.system(size: 20, weight: .semibold))
                HStack(spacing: 10) {
                    Sparrow(color: .speaker(uid), size: 40)
                    Text(session.meeting.name(uid)).fontWeight(.medium).lineLimit(1)
                }
                nameField
                if let match = session.suggestion(uid), name.isEmpty {
                    Button { name = match } label: {
                        Label(L("비슷한 목소리: \(match)", "Similar voice: \(match)"), systemImage: "waveform")
                    }.buttonStyle(Outline()).help(L("이 이름 입력", "Use this name"))
                }
                Text(L("이 화자의 모든 발언에 적용됩니다. 이름을 지우면 기본 번호로 돌아갑니다.", "Applies to everything this speaker said. Clear the name to go back to a number."))
                    .fixedSize(horizontal: false, vertical: true).lineSpacing(3).foregroundStyle(Color.secondaryInk)
                if session.opened {
                    EmptyView()
                } else if session.book.enabled && session.phase != .example {
                    VStack(alignment: .leading, spacing: 5) {
                        Toggle(L("이 목소리 기억하기", "Remember this voice"), isOn: $remember).toggleStyle(.checkbox).fontWeight(.medium)
                        Text(L("다음 회의부터 목소리를 비교해 이름을 자동으로 표시합니다. 목소리 특징만 암호화해 이 Mac에 저장합니다.", "From the next meeting, the name appears automatically when the voice matches. Only voice traits are stored, encrypted on this Mac."))
                            .font(.system(size: 12)).lineSpacing(3).foregroundStyle(Color.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                        if remember && session.needsMoreSpeech(uid) {
                            Text([.live, .finishing].contains(session.phase)
                                 ? L("아직 말한 시간이 짧습니다. 3초 이상 말하면 저장합니다.", "Too little speech so far. The voice is saved after 3 seconds of speech.")
                                 : L("말한 시간이 3초보다 짧아 목소리를 저장할 수 없습니다.", "There is less than 3 seconds of speech, so the voice can't be saved."))
                                .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } else if session.phase != .example {
                    Text(L("목소리 기억이 꺼져 있습니다. 설정에서 켤 수 있습니다.", "Voice memory is off. You can turn it on in Settings."))
                        .font(.system(size: 12)).foregroundStyle(Color.secondaryInk)
                }
            }
            HStack {
                Spacer()
                Button(L("취소", "Cancel")) { dismiss() }.buttonStyle(Outline()).keyboardShortcut(.cancelAction)
                Button(L("적용", "Apply")) { apply() }.buttonStyle(Action(compact: true)).keyboardShortcut(.defaultAction)
                    .disabled(invalid)
            }
        }.padding(28).frame(width: 430).foregroundStyle(Color.ink)
            .background(Color.canvas)
    }

    var nameField: some View {
        TextField(L("참여자 이름", "Participant name"), text: $name).font(.system(size: 15))
            .textFieldStyle(.plain).padding(12).background(Color.raised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .onSubmit { apply() }
    }

    var invalid: Bool {
        choice.index != nil && (Meeting.singleLine(phrase).isEmpty || (uid == "new" && Meeting.singleLine(name).isEmpty))
    }

    func apply() {
        guard !invalid else { return }
        if let index = choice.index {
            guard session.meeting.rows.indices.contains(index), session.meeting.rows[index] == choice.speech else {
                dismiss()
                return
            }
            var id = uid
            if uid == "new" {
                let used = Array(session.meeting.names.keys) + session.meeting.participants
                let highest = used.compactMap { Int($0.dropFirst()) }.max() ?? 0
                id = "s\(highest + 1)"
                session.rename(id, to: name, remember: false)
            }
            session.correct(index, to: id, text: phrase)
        } else {
            session.rename(uid, to: name, remember: remember)
        }
        dismiss()
    }
}

struct MainView: View {
    @ObservedObject var session: Session

    var body: some View {
        Group {
            if session.phase == .setup || session.phase == .checking {
                Setup(session: session)
            } else if session.phase == .library {
                LibraryView(session: session)
            } else {
                MeetingView(session: session)
            }
        }
        .frame(minWidth: 900, minHeight: 650)
        .ignoresSafeArea()
    }
}
