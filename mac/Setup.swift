import SwiftUI

struct Setup: View {
    @ObservedObject var session: Session
    @ViewState private var managing = false
    var busy: Bool { session.phase == .checking }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(L("설정", "Settings")).font(.system(size: 13, weight: .semibold))
                Spacer()
                Button(L("예시 회의 보기", "See an Example")) { session.showExample() }.buttonStyle(Tool()).disabled(busy)
            }.padding(.leading, 84).padding(.trailing, 14).frame(height: 52)
            WaitingWire(names: session.book.people.map(\.name))
                .frame(height: 178).frame(maxWidth: .infinity)
            VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                section(L("오프라인, 암호화 저장", "Offline and Encrypted")) {
                    Text(L("네트워크 없이 이 Mac에서만 작동하고, 전문과 녹음, 목소리를 AES-256으로 암호화해 저장합니다.",
                           "Works only on this Mac, with no network. Transcripts, recordings and voices are saved with AES-256 encryption."))
                        .foregroundStyle(Color.secondaryInk).fixedSize(horizontal: false, vertical: true)
                } control: {
                    Image(systemName: "lock.shield.fill").font(.system(size: 22)).foregroundStyle(Color.leaf).accessibilityHidden(true)
                }
                Rectangle().fill(Color.subtle).frame(height: 1)
                section(L("목소리 기억", "Voice Memory")) {
                    if session.book.locked {
                        AlertLine(text: L("키체인의 암호 키를 사용할 수 없어 목소리를 읽지 못했습니다.", "The key in your keychain is not available, so voices can't be read."))
                    } else if session.book.damaged {
                        AlertLine(text: L("저장된 목소리 파일을 읽지 못했습니다.", "Couldn't read the saved voices file."))
                    } else {
                        Text(L("이름을 입력한 사람을 다음 회의에서 알아봅니다.", "Recognizes people you named in earlier meetings.")).foregroundStyle(Color.secondaryInk)
                    }
                } control: {
                    HStack(spacing: 14) {
                        if session.book.locked {
                            Button(L("다시 시도", "Try Again")) {
                                KeyStore.shared.retry()
                                session.loadVoices { VoiceBook(file: VoiceBook.standardFile, key: KeyStore.shared.key) }
                            }.buttonStyle(Outline())
                        }
                        if !session.book.people.isEmpty || session.book.damaged {
                            Button(session.book.damaged ? L("해결", "Fix") : L("\(session.book.people.count)명 관리", "Manage \(session.book.people.count)")) { managing = true }
                                .buttonStyle(Outline()).disabled(busy)
                        }
                        Toggle(L("목소리 기억", "Voice Memory"), isOn: Binding(get: { session.book.enabled },
                                                       set: { session.setVoiceMemory($0) }))
                            .toggleStyle(.switch).labelsHidden().disabled(session.book.damaged || session.book.locked)
                    }
                }
                Rectangle().fill(Color.subtle).frame(height: 1)
                section(L("내장 모델", "Built-in Models")) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L("음성 인식 Cohere Transcribe 2.0, 화자 구분 pyannote Community-1", "Speech recognition: Cohere Transcribe 2.0 (Korean). Speaker separation: pyannote Community-1."))
                            .foregroundStyle(Color.secondaryInk).fixedSize(horizontal: false, vertical: true)
                        status
                    }
                } control: {
                    if busy {
                        Button(L("점검 취소", "Cancel Check")) { session.reset() }.buttonStyle(Outline())
                    } else if session.installed {
                        Button(L("점검", "Check")) { session.checkModels() }.buttonStyle(Outline())
                            .help(L("마이크를 켜지 않고 파일과 실행을 확인합니다.", "Checks the files and runs the models without turning on the mic."))
                    }
                }
            }.frame(maxWidth: 600).padding(.horizontal, 40).frame(maxHeight: .infinity)
            Rectangle().fill(Color.subtle).frame(height: 1)
            HStack {
                Spacer()
                if session.installed {
                    Button(L("완료", "Done")) { session.reset() }.buttonStyle(Action()).disabled(busy)
                        .keyboardShortcut(.defaultAction)
                }
            }.padding(.horizontal, 24).frame(height: 88)
            }.modifier(Sheet())
        }
        .foregroundStyle(Color.ink).background(Sky())
        .sheet(isPresented: $managing) { VoiceList(session: session) }
    }

    @ViewBuilder var status: some View {
        if !session.installed {
            AlertLine(text: L("앱에 필요한 파일이 없습니다. \(AppName.display) ZIP을 다시 풀고 압축을 푼 앱을 열어 주세요.", "Required files are missing. Unzip \(AppName.display) again and open the unzipped app."))
        } else if busy {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(session.status).foregroundStyle(Color.secondaryInk)
            }
        } else if !session.error.isEmpty {
            AlertLine(text: session.error)
        } else if session.verified {
            Label(L("두 모델의 파일과 실행을 확인했습니다.", "Both models are intact and running."), systemImage: "checkmark.circle.fill")
                .fontWeight(.medium).foregroundStyle(Color.leaf)
        }
    }

    func section<Content: View, Control: View>(_ title: String, @ViewBuilder content: () -> Content,
                                              @ViewBuilder control: () -> Control) -> some View {
        HStack(alignment: .center, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.system(size: 17, weight: .semibold))
                content().font(.system(size: 13)).lineSpacing(3)
            }.frame(maxWidth: .infinity, alignment: .leading)
            control()
        }.padding(.vertical, 18)
    }
}
