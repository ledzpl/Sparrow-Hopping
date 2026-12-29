import SwiftUI

struct VoiceList: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: Session
    private enum Removal { case one(String), all }
    @ViewState private var removing: Removal?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "person.wave.2").font(.system(size: 20)).foregroundStyle(Color.leaf)
                    .accessibilityHidden(true)
                Text(L("저장된 목소리", "Saved Voices")).font(.display(21)).accessibilityAddTraits(.isHeader)
            }
            Text(L("참여자의 동의를 받고 사용하세요. 이름과 목소리 특징은 암호화해 이 Mac에만 저장합니다.",
                   "Ask participants for consent first. Names and voice traits are encrypted and saved only on this Mac."))
                .lineSpacing(3).foregroundStyle(Color.secondaryInk).fixedSize(horizontal: false, vertical: true)
            if session.book.damaged {
                AlertLine(text: L("파일을 읽지 못했습니다. 모두 삭제하면 다시 사용할 수 있습니다.", "Couldn’t read the file. Delete all to start using it again."))
            }
            if session.book.saveFailed {
                AlertLine(text: L("변경 내용을 저장하지 못했습니다. 저장 공간과 폴더 접근 권한을 확인해 주세요.", "Couldn’t save the change. Check free space and folder permissions."))
            }
            if session.book.people.isEmpty {
                if !session.book.damaged {
                    Text(L("회의에서 화자 이름을 입력하면 여기에 추가됩니다.", "People you name in a meeting appear here."))
                        .frame(maxWidth: .infinity, minHeight: 120).foregroundStyle(Color.secondaryInk)
                }
            } else {
                voices
            }
            HStack {
                if !session.book.people.isEmpty || session.book.damaged {
                    Button(L("모두 삭제", "Delete All")) { removing = .all }.buttonStyle(Outline())
                }
                Spacer()
                Button(L("닫기", "Close")) { dismiss() }.buttonStyle(Action(compact: true)).keyboardShortcut(.cancelAction)
            }
        }.padding(26).frame(width: 460).foregroundStyle(Color.ink)
            .background(Color.canvas)
            .alert(confirmation, isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                   presenting: removing) { target in
                Button(L("취소", "Cancel"), role: .cancel) {}
                Button(L("삭제", "Delete"), role: .destructive) {
                    switch target {
                    case .one(let name): session.forgetVoice(name)
                    case .all: session.forgetAllVoices()
                    }
                }
            } message: { _ in
                Text(L("기존 회의록은 그대로 유지되며 다음 회의부터 이름을 다시 입력해야 합니다.",
                       "Existing transcripts stay as they are. You’ll need to enter the name again in future meetings."))
            }
    }

    private var confirmation: String {
        if case .one(let name) = removing { return L("\(name) 님의 목소리를 삭제할까요?", "Delete the voice saved for \(name)?") }
        return L("저장된 목소리를 모두 삭제할까요?", "Delete all saved voices?")
    }

    private var voices: some View {
        let people = session.book.people
        return ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(people.enumerated()), id: \.element.id) { index, person in
                    HStack(spacing: 12) {
                        Sparrow(color: .speaker("s\(index + 1)", scarf: true), size: 39)
                        Text(person.name).font(.system(size: 15, weight: .semibold)).lineLimit(1).help(person.name)
                        Spacer()
                        Text(L("표본 \(person.samples.count)개", "Samples: \(person.samples.count)"))
                            .font(.system(size: 12)).foregroundStyle(Color.secondaryInk).fixedSize()
                        Button { removing = .one(person.name) } label: {
                            Image(systemName: "trash").foregroundStyle(Color.stopRed)
                                .frame(width: 30, height: 30).contentShape(Rectangle())
                        }.buttonStyle(.plain).help(L("\(person.name) 목소리 삭제", "Delete voice of \(person.name)"))
                            .accessibilityLabel(L("\(person.name) 목소리 삭제", "Delete voice of \(person.name)"))
                    }.frame(height: 58)
                    if index != people.count - 1 { Rule().padding(.leading, 51) }
                }
            }.padding(.horizontal, 15)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(236, CGFloat(people.count) * 59))
        .padding(.vertical, 4).modifier(Surface(radius: 16))
    }
}
