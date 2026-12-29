import SwiftUI

/// Kept in one view while models load and the first few seconds are transcribed.
struct Welcome: View {
    @ObservedObject var session: Session
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        GeometryReader { area in
            let idle = session.phase == .idle
            let alert = !session.error.isEmpty || !session.recovered.isEmpty || (idle && session.inputAdvice != nil)
            let short = area.size.height < 568
            let desired = area.size.height * (idle ? 0.33 : 0.43) + max(0, area.size.height - 680) * 0.23
            let perch = max(93, min(area.size.width * 0.55, desired - (alert ? 54 : 0) - (idle && short ? 34 : 0)))
            ScrollView {
                VStack(spacing: 0) {
                    WaitingWire(names: session.book.enabled ? session.book.people.map(\.name) : [],
                                beat: session.phase == .live ? 1 : 0, compact: short && idle)
                        .frame(height: perch + (short && alert ? 30 : 38))
                    Text(title).font(.display(short ? 28 : 34)).tracking(-0.65).multilineTextAlignment(.center)
                        .padding(.top, session.book.people.isEmpty || !session.book.enabled ? 2 : 14)
                        .accessibilityAddTraits(.isHeader)
                    Text(detail).font(.system(size: short ? 14 : 15)).multilineTextAlignment(.center)
                        .lineSpacing(4).foregroundStyle(Color.secondaryInk).padding(.top, 9)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 670).padding(.horizontal, 24)
                    if idle {
                        InputChoices(session: session).padding(.top, alert || short ? 15 : 29)
                        if let advice = session.inputAdvice {
                            Label(advice, systemImage: "exclamationmark.triangle.fill")
                                .font(.system(size: 13, weight: .medium)).lineSpacing(2)
                                .foregroundStyle(Color.caution).multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 660).padding(.horizontal, 24).padding(.top, 10)
                        }
                    }
                    MeetingProblem(session: session).frame(maxWidth: 760)
                    if idle && session.error.isEmpty && !session.recovered.isEmpty {
                        Label(session.recovered, systemImage: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .medium)).foregroundStyle(Color.leaf).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 24).padding(.top, 12)
                    }
                    if idle {
                        Button { session.start() } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "mic.fill").font(.system(size: 18, weight: .medium))
                                Text(L("회의 시작", "Start Meeting"))
                                Text("⌘R").font(.display(12, weight: .semibold)).padding(.horizontal, 6).frame(height: 21)
                                    .background(Color.onPine.opacity(0.14), in: RoundedRectangle(cornerRadius: 6))
                                    .padding(.leading, 6).accessibilityHidden(true)
                            }
                        }
                        .buttonStyle(Action(large: true))
                        .help(L("회의 시작 ⌘R", "Start meeting ⌘R")).padding(.top, alert && short ? 4 : alert || short ? 14 : 26)
                    }
                    Spacer(minLength: 8)
                    if idle { LocalOnly(expanded: true).padding(.bottom, area.size.height < 620 ? 12 : 22) }
                }
                .frame(maxWidth: .infinity, minHeight: area.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(alignment: .top) {
                Sky().frame(height: (perch + windowBarHeight) * 1.58).offset(y: -windowBarHeight)
            }
            .animation(still ? nil : .easeInOut(duration: 0.32), value: idle)
        }
        .onAppear { session.refreshInputs() }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
            if session.phase == .idle { session.refreshInputs() }
        }
    }

    private var title: String {
        switch session.phase {
        case .live: return L("듣고 있어요", "Listening")
        case .loading: return L("회의를 준비하고 있어요", "Getting ready")
        case .finishing: return L("녹음이 끝났어요", "Recording finished")
        case .finished: return L("인식된 발언이 없습니다", "No speech was recognized")
        default: return L("회의를 시작할까요?", "Ready to meet?")
        }
    }

    private var detail: String {
        switch session.phase {
        case .live:
            switch session.liveText {
            case .preparing: return L("녹음 중입니다. 음성 엔진이 준비되면 첫 발언부터 표시됩니다.", "Recording. Once the speech engine is ready, text appears from the first words.")
            case .running: return L("말씀하시면 몇 초 뒤에 화자별 발언이 표시됩니다.", "Speech appears here by speaker after a few seconds.")
            case .stopped: return L("녹음 중입니다. 전문은 회의가 끝난 뒤에 표시됩니다.", "Recording. The transcript appears after the meeting.")
            }
        case .loading, .finishing: return session.status
        case .finished: return L("시스템 설정에서 마이크와 입력 음량을 확인해 주세요.", "Check the microphone and input volume in System Settings.")
        default: return L("마이크를 테이블 가운데에 놓고 참석자에게 녹음 사실을 알려 주세요.",
                          "Place the mic in the middle of the table and let everyone know you’re recording.")
        }
    }
}

private struct InputChoices: View {
    @ObservedObject var session: Session

    var body: some View {
        HStack(spacing: 0) {
            Menu {
                Picker(L("마이크", "Microphone"), selection: $session.inputID) {
                    Text(L("시스템 설정: \(session.standardInputName)", "System: \(session.standardInputName)")).tag("")
                    Divider()
                    ForEach(session.inputs) { Text($0.name).tag($0.id) }
                    if !session.inputID.isEmpty && !session.inputs.contains(where: { $0.id == session.inputID }) {
                        Text(L("연결되지 않은 마이크", "Disconnected microphone")).tag(session.inputID)
                    }
                }.pickerStyle(.inline).labelsHidden()
            } label: {
                Choice(symbol: "mic", label: L("마이크", "Microphone"), value: mic)
            }
            .help(mic).frame(maxWidth: 294)
            Rule(vertical: true).frame(height: 32)
            Menu {
                Picker(L("회의 언어", "Spoken language"), selection: $session.language) {
                    Text(SpeechLanguage.name(SpeechLanguage.auto)).tag(SpeechLanguage.auto)
                    Divider()
                    ForEach(SpeechLanguage.codes, id: \.self) { Text(SpeechLanguage.name($0)).tag($0) }
                }.pickerStyle(.inline).labelsHidden()
            } label: {
                Choice(symbol: "globe", label: L("회의 언어", "Spoken"), value: SpeechLanguage.name(session.language))
            }.frame(width: 160)
                .help(L("가장 많이 쓰는 언어를 고르세요. 짧은 말은 자동 감지보다 정확합니다.",
                        "Choose the language spoken most. Short remarks come out better than with detection."))
            Rule(vertical: true).frame(height: 32)
            Menu {
                Picker(L("최대 인원", "Max people"), selection: $session.limit) {
                    Text(L("자동", "Auto")).tag(0)
                    Divider()
                    ForEach(2...16, id: \.self) { count in Text(L("\(count)명", "\(count)")).tag(count) }
                }.pickerStyle(.inline).labelsHidden()
            } label: {
                Choice(symbol: "person.2", label: L("최대 인원", "Max people"),
                       value: session.limit == 0 ? L("자동", "Auto") : L("\(session.limit)명", "\(session.limit)"))
            }.frame(width: 164)
                .help(L("참석 인원의 상한을 아는 경우에만 바꾸세요.", "Change this only if you know the most people who will attend."))
        }
        .menuStyle(.button).menuIndicator(.hidden).buttonStyle(.plain)
        .padding(5).frame(maxWidth: 632).modifier(Surface(radius: 21, floating: true)).padding(.horizontal, 16)
    }

    private var mic: String {
        let name = session.input?.name ?? L("연결된 마이크 없음", "No microphone connected")
        if !session.inputID.isEmpty && session.inputID != session.input?.id {
            return L("시스템 설정: \(name)", "System: \(name)")
        }
        return name
    }
}

private struct Choice: View {
    let symbol: String
    let label: String
    let value: String
    @ViewState private var hovered = false
    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: symbol).font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color.leaf).frame(width: 23).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(label).font(.system(size: 12)).foregroundStyle(Color.secondaryInk)
                Text(value).font(.system(size: 14, weight: .semibold)).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.secondaryInk).accessibilityHidden(true)
        }
        .padding(.horizontal, 15).frame(height: 56).frame(maxWidth: .infinity)
        .background(hovered ? Color.leaf.opacity(0.07) : .clear, in: RoundedRectangle(cornerRadius: 16))
        .contentShape(Rectangle()).onHover { hovered = $0 }
        .accessibilityElement(children: .combine)
    }
}
