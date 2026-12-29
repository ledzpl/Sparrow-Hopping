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

    private enum Field { case name, phrase }
    @FocusState private var focus: Field?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Sparrow(color: .speaker(uid, scarf: true), size: 58, happy: true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(choice.speech == nil ? L("화자 이름 변경", "Rename Speaker") : L("발언 수정", "Edit Remark"))
                        .font(.display(21)).accessibilityAddTraits(.isHeader)
                    if let original = choice.speech {
                        Text(timestamp(original.start) + "  ·  " + L("이 발언만 수정합니다.", "Only this remark will change."))
                            .monospacedDigit().foregroundStyle(Color.secondaryInk)
                    } else {
                        Text(session.meeting.name(uid)).font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.speaker(uid)).lineLimit(1)
                    }
                }
            }

            if choice.speech != nil {
                remark
            } else {
                rename
            }
            HStack(spacing: 9) {
                Spacer()
                Button(L("취소", "Cancel")) { dismiss() }.buttonStyle(Outline()).keyboardShortcut(.cancelAction)
                Button(L("적용", "Apply")) { apply() }.buttonStyle(Action(compact: true)).keyboardShortcut(.defaultAction)
                    .disabled(invalid)
            }.padding(.top, 4)
        }
        .padding(26).frame(width: 460).foregroundStyle(Color.ink).tint(Color.leaf)
        .background(Color.canvas)
        .onAppear { focus = choice.index == nil ? .name : .phrase }
        .onChange(of: uid) { _, id in focus = id == "new" ? .name : .phrase }
    }

    @ViewBuilder private var remark: some View {
        HStack(spacing: 12) {
            Text(L("화자", "Speaker")).fontWeight(.semibold)
            Menu {
                Picker(L("화자", "Speaker"), selection: $uid) {
                    ForEach(session.meeting.participants, id: \.self) { id in
                        Text(session.meeting.name(id)).tag(id)
                    }
                    Text(L("화자 미확인", "Unknown speaker")).tag("unknown")
                    Divider()
                    Text(L("새 화자 추가…", "Add New Speaker…")).tag("new")
                }.pickerStyle(.inline).labelsHidden()
            } label: {
                HStack(spacing: 8) {
                    Circle().fill(Color.speaker(uid, scarf: true)).frame(width: 8, height: 8)
                    Text(uid == "new" ? L("새 화자", "New Speaker") : session.meeting.name(uid))
                        .font(.system(size: 14, weight: .medium)).lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
                }
                .padding(.horizontal, 12).frame(height: 36)
                .modifier(EditorField(focused: false)).contentShape(Rectangle())
            }
            .menuStyle(.button).menuIndicator(.hidden).buttonStyle(.plain)
        }
        if uid == "new" {
            nameField
            if session.book.enabled && session.phase != .example && !session.opened {
                Text(L("여기서 추가한 이름은 목소리를 저장하지 않습니다.", "No voice traits are saved for a name added here."))
                    .font(.system(size: 12)).foregroundStyle(Color.secondaryInk)
            }
        }
        TextEditor(text: $phrase).font(.system(size: 16)).lineSpacing(5)
            .scrollContentBackground(.hidden).padding(10).frame(height: 126)
            .focused($focus, equals: .phrase)
            .modifier(EditorField(focused: focus == .phrase))
            .accessibilityLabel(L("발언 내용", "Remark text"))
    }

    @ViewBuilder private var rename: some View {
        nameField
        if let match = session.suggestion(uid), name.isEmpty {
            Button { name = match } label: {
                Label(L("비슷한 목소리: \(match)", "Similar voice: \(match)"), systemImage: "waveform")
                    .lineLimit(1)
            }.buttonStyle(Outline()).help(L("이 이름 입력", "Use this name"))
        }
        Text(L("이번 회의에서 이 화자의 모든 발언에 적용됩니다. 이름을 지우면 기본 번호로 돌아갑니다.",
               "This name applies to all of this speaker’s remarks in this meeting. Clear it to restore the speaker number."))
            .fixedSize(horizontal: false, vertical: true).lineSpacing(3).foregroundStyle(Color.secondaryInk)
        if !session.opened && session.phase != .example {
            if session.book.enabled {
                VStack(alignment: .leading, spacing: 7) {
                    Toggle(L("이 목소리 기억하기", "Remember this voice"), isOn: $remember)
                        .toggleStyle(.switch).controlSize(.small).font(.system(size: 14, weight: .semibold))
                    Text(L("목소리 특징을 암호화해 이 Mac에 저장하고 다음 회의에서 이름을 자동으로 표시합니다.",
                           "Voice traits are encrypted on this Mac to recognize this speaker in future meetings."))
                        .font(.system(size: 12)).lineSpacing(3).foregroundStyle(Color.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                    if remember && session.needsMoreSpeech(uid) {
                        Text([.live, .finishing].contains(session.phase)
                             ? L("3초 이상 말하면 목소리를 저장합니다.", "The voice is saved after 3 seconds of speech.")
                             : L("발언이 3초보다 짧아 목소리를 저장할 수 없습니다.", "This speaker spoke for less than 3 seconds, too briefly to save their voice."))
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.caution)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(15).modifier(Surface(radius: 15))
            } else {
                Text(L("목소리 기억이 꺼져 있습니다. 설정에서 켤 수 있습니다.", "Voice memory is off. You can turn it on in Settings."))
                    .font(.system(size: 12)).foregroundStyle(Color.secondaryInk)
            }
        }
    }

    private var nameField: some View {
        HStack {
            TextField(L("참여자 이름", "Participant name"), text: $name).font(.system(size: 16))
                .textFieldStyle(.plain).focused($focus, equals: .name).onSubmit { apply() }
            if name.count >= 24 {
                Text("\(Meeting.singleLine(name).count) / 32").monospacedDigit().fixedSize()
                    .foregroundStyle(nameTooLong ? Color.stopRed : Color.secondaryInk)
            }
        }.padding(13).modifier(EditorField(focused: focus == .name))
    }

    private var nameTooLong: Bool {
        (choice.index == nil || uid == "new") && Meeting.singleLine(name).count > 32
    }

    private var invalid: Bool {
        nameTooLong || (choice.index != nil && (Meeting.singleLine(phrase).isEmpty || (uid == "new" && Meeting.singleLine(name).isEmpty)))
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

private struct EditorField: ViewModifier {
    let focused: Bool
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        content.background(Color.panel, in: shape)
            .overlay(shape.strokeBorder(focused ? Color.leaf : Color.subtle, lineWidth: focused ? 2 : 1))
    }
}
