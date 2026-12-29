import SwiftUI

struct Setup: View {
    @ObservedObject var session: Session
    @Environment(\.windowLayout) private var layout
    @ViewState private var managing = false
    @ViewState private var privacy = false
    @ViewState private var consent = false
    @ViewState private var keySheet: KeySheet.Mode?
    @AppStorage(ReadingSize.key) private var readingSize = ReadingSize.standard
    private var busy: Bool { session.phase == .checking }

    var body: some View {
        VStack(spacing: 0) {
            WindowBar(title: L("설정", "Settings"), privacy: false) {
                if session.installed {
                    Button(L("완료", "Done")) { session.reset() }.buttonStyle(Action(compact: true))
                        .disabled(busy).keyboardShortcut(.defaultAction)
                }
            }
            WaitingWire(names: session.book.people.map(\.name), compact: true).frame(height: layout.short ? 118 : 155)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    section("lock.shield", L("오프라인 처리와 암호화", "Offline and Encrypted")) {
                        Text(L("이 Mac에서만 음성을 처리하고 전문과 녹음, 목소리 특징은 AES-256으로 암호화합니다.",
                               "Speech is processed on this Mac. Transcripts, recordings and voice traits are encrypted with AES-256."))
                    } control: {
                        Button { privacy = true } label: {
                            Label(L("자세히", "Details"), systemImage: "info.circle")
                        }.buttonStyle(Outline())
                            .popover(isPresented: $privacy) { PrivacyDetail() }
                    }
                    Rule().padding(.leading, 52)
                    section("person.wave.2", L("목소리 기억", "Voice Memory")) {
                        memoryNote
                    } control: {
                        memoryControls
                    }
                    Rule().padding(.leading, 52)
                    section("key", L("암호 키 백업", "Key Backup")) {
                        Text(L("키를 잃으면 회의록을 열 수 없습니다. 암호로 보호한 백업을 다른 곳에 보관하세요.",
                               "Without the key, no meeting can be opened. Keep a password-protected backup somewhere else."))
                    } control: {
                        HStack(spacing: 8) {
                            Button(L("백업", "Back Up")) { keySheet = .backup }.buttonStyle(Outline())
                            Button(L("복원", "Restore")) { keySheet = .restore }.buttonStyle(Outline())
                        }.disabled(busy)
                    }
                    Rule().padding(.leading, 52)
                    section("textformat.size", L("전문 글자 크기", "Transcript Text Size")) {
                        Text(L("오늘 회의를 시작하겠습니다.", "Let’s start today’s meeting."))
                            .font(.system(size: CGFloat(readingSize.rawValue))).foregroundStyle(Color.ink)
                    } control: {
                        if layout.narrow { textSize.pickerStyle(.menu) }
                        else { textSize.pickerStyle(.segmented) }
                    }
                    Rule().padding(.leading, 52)
                    section("cpu", L("내장 모델", "Built-in Models")) {
                        Text(L("14개 언어의 음성 인식에 Cohere Transcribe 2.0을, 화자 구분에 pyannote Community-1을 사용합니다.",
                               "Cohere Transcribe 2.0 transcribes speech in 14 languages and pyannote Community-1 distinguishes speakers."))
                        status
                    } control: {
                        if busy {
                            Button(L("점검 취소", "Cancel Check")) { session.reset() }.buttonStyle(Outline())
                        } else if session.installed {
                            Button(L("점검", "Check")) { session.checkModels() }.buttonStyle(Outline())
                                .help(L("마이크를 켜지 않고 파일과 실행을 확인합니다.", "Checks the files and runs the models without turning on the mic."))
                        }
                    }
                    Rule().padding(.leading, 52)
                    section("stethoscope", L("문제 해결", "Troubleshooting")) {
                        Text(L("오류 기록을 파일로 저장합니다. 이름, 발언, 소리는 들어 있지 않습니다.",
                               "Saves a log of errors. It contains no names, words or sound."))
                    } control: {
                        Button(L("기록 저장", "Save Log")) { session.saveDiagnostics() }.buttonStyle(Outline())
                    }
                }
                .padding(.horizontal, layout.narrow ? 18 : 26).padding(.vertical, 4)
                .modifier(Surface(radius: 23)).frame(maxWidth: 734).padding(.horizontal, layout.narrow ? 16 : 40)
                .padding(.top, layout.short ? 10 : 28).padding(.bottom, 28).frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .foregroundStyle(Color.ink)
        .background(alignment: .top) { Sky(compact: true).frame(height: layout.short ? 225 : 282) }
        .background(Color.canvas)
        .sheet(isPresented: $managing) { VoiceList(session: session) }
        .sheet(item: $keySheet) { KeySheet(session: session, mode: $0) }
        .alert(L("목소리 기억을 켤까요?", "Turn on voice memory?"), isPresented: $consent) {
            Button(L("취소", "Cancel"), role: .cancel) {}
            Button(L("동의를 받고 켜기", "Turn On with Consent")) { session.setVoiceMemory(true) }
        } message: {
            Text(L("이름을 입력한 참여자의 목소리 특징을 이 Mac에 저장합니다. 사람을 식별하는 민감한 정보일 수 있으니 참여자에게 알리고 동의를 받아 주세요.",
                   "Voice traits of people you name are saved on this Mac. They can identify a person, so tell participants and get their consent."))
        }
        .onExitCommand { if !busy && session.installed { session.reset() } }
    }

    private var textSize: some View {
        Picker(L("전문 글자 크기", "Transcript text size"), selection: $readingSize) {
            ForEach(ReadingSize.allCases, id: \.self) { size in
                Text(size.title).tag(size)
            }
        }.labelsHidden().fixedSize()
    }

    @ViewBuilder private var memoryNote: some View {
        if session.book.locked {
            AlertLine(text: L("키체인의 암호 키를 사용할 수 없어 목소리를 읽지 못했습니다.", "The key in your keychain is not available, so voices can’t be read."))
        } else if session.book.damaged {
            AlertLine(text: L("저장된 목소리 파일을 읽지 못했습니다.", "Couldn’t read the saved voices file."))
        } else if session.book.saveFailed {
            AlertLine(text: L("변경 내용을 저장하지 못했습니다. 저장 공간과 폴더 접근 권한을 확인해 주세요.", "Couldn’t save the change. Check free space and folder permissions."))
        } else if !session.book.enabled && !session.book.people.isEmpty {
            Text(L("기억을 꺼도 저장된 목소리는 직접 삭제할 때까지 남습니다.", "Saved voices remain on this Mac until you delete them."))
        } else {
            Text(L("이름을 입력한 사람을 다음 회의에서 알아봅니다. 먼저 참여자의 동의를 받아 주세요.",
                   "Recognize speakers you’ve named in earlier meetings. Ask for their consent first."))
        }
    }

    private var memoryControls: some View {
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
            Toggle(L("목소리 기억", "Voice Memory"), isOn: Binding(get: { session.book.enabled }, set: { $0 ? consent = true : session.setVoiceMemory(false) }))
                .toggleStyle(.switch).labelsHidden().disabled(session.book.damaged || session.book.locked)
        }
    }

    @ViewBuilder private var status: some View {
        if !session.installed {
            AlertLine(text: L("앱에 필요한 파일이 없습니다. \(AppName.display) ZIP을 다시 풀고 압축을 푼 앱을 열어 주세요.", "Required files are missing. Unzip \(AppName.display) again and open the unzipped app."))
        } else if busy {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(session.status)
            }
        } else if !session.error.isEmpty {
            AlertLine(text: session.error)
        } else if session.verified {
            Label(L("두 모델의 파일과 실행을 확인했습니다.", "Both models passed the check."), systemImage: "checkmark.circle.fill")
                .fontWeight(.medium).foregroundStyle(Color.leaf)
        }
    }

    private func section<Content: View, Control: View>(_ symbol: String, _ title: String,
                    @ViewBuilder content: () -> Content, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 16) {
            Image(systemName: symbol).font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color.leaf).frame(width: 36, height: 36)
                .background(Color.leaf.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
                content()
            }
            .font(.system(size: 13)).foregroundStyle(Color.secondaryInk).lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            control().fixedSize()
        }.padding(.vertical, layout.short ? 12 : 21)
    }
}
