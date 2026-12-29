import SwiftUI

struct VoiceList: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: Session
    @ViewState private var confirming = false

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            Text(L("저장된 목소리", "Saved Voices")).font(.system(size: 20, weight: .semibold))
            Text(L("이름과 목소리 특징을 암호화해 이 Mac에만 저장합니다. 참여자에게 목소리 특징이 저장된다는 점을 알려 주세요.", "Names and voice traits are encrypted and saved only on this Mac. Let participants know their voice traits are saved."))
                .lineSpacing(3).foregroundStyle(Color.secondaryInk).fixedSize(horizontal: false, vertical: true)
            if session.book.damaged {
                AlertLine(text: L("파일을 읽지 못했습니다. 모두 삭제하면 다시 사용할 수 있습니다.", "Couldn't read the file. Delete all to start using it again."))
            }
            if session.book.saveFailed {
                AlertLine(text: L("변경 내용을 저장하지 못했습니다. 저장 공간과 폴더 접근 권한을 확인해 주세요.", "Couldn't save the change. Check free space and folder permissions."))
            }
            if session.book.people.isEmpty {
                Text(session.book.damaged ? "" : L("회의에서 화자 이름을 입력하면 여기에 추가됩니다.", "People you name in a meeting appear here."))
                    .frame(maxWidth: .infinity, minHeight: 120).foregroundStyle(Color.secondaryInk)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(session.book.people) { person in
                            HStack(spacing: 12) {
                                Sparrow(color: .remembered, size: 30)
                                Text(person.name).font(.system(size: 14, weight: .medium)).lineLimit(1)
                                Spacer()
                                Text(L("회의 표본 \(person.samples.count)개", "Meeting samples: \(person.samples.count)")).font(.system(size: 12))
                                    .foregroundStyle(Color.secondaryInk)
                                Button { session.forgetVoice(person.name) } label: {
                                    Image(systemName: "trash").foregroundStyle(Color.stopRed)
                                }.buttonStyle(.plain).help(L("\(person.name) 목소리 삭제", "Delete voice of \(person.name)"))
                                    .accessibilityLabel(L("\(person.name) 목소리 삭제", "Delete voice of \(person.name)"))
                            }.padding(.vertical, 10)
                            Rectangle().fill(Color.subtle).frame(height: 1)
                        }
                    }
                }.frame(height: 220)
            }
            HStack {
                if !session.book.people.isEmpty || session.book.damaged {
                    Button(L("모두 삭제", "Delete All")) { confirming = true }.buttonStyle(Outline())
                }
                Spacer()
                Button(L("닫기", "Close")) { dismiss() }.buttonStyle(Action(compact: true)).keyboardShortcut(.cancelAction)
            }
        }.padding(28).frame(width: 430).foregroundStyle(Color.ink)
            .background(Color.canvas)
            .alert(L("저장된 목소리를 모두 삭제할까요?", "Delete all saved voices?"), isPresented: $confirming) {
                Button(L("취소", "Cancel"), role: .cancel) {}
                Button(L("모두 삭제", "Delete All"), role: .destructive) { session.forgetAllVoices() }
            } message: { Text(L("다음 회의부터 이름을 다시 입력해야 합니다.", "You will need to enter names again from the next meeting.")) }
    }
}
