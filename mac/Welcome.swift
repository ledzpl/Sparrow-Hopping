import SwiftUI

/// Kept in one view while models load and the first few seconds are transcribed.
struct Welcome: View {
    @ObservedObject var session: Session
    @ViewState private var greeting = 0
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        GeometryReader { area in
            let idle = session.phase == .idle
            let advice = idle ? session.inputAdvice : nil
            let alert = !session.error.isEmpty || !session.recovered.isEmpty || advice != nil
            let height = area.size.height + windowBarHeight
            let short = height < 630
            let reserve: CGFloat = idle ? (short ? 265 : 324) : 139
            let heading = max(short ? 193 : 226, min(height * (idle ? 0.49 : 0.57), height - reserve - (alert ? 65 : 0)))
            let gap: CGFloat = short ? 58 : 78

            ScrollView {
                VStack(spacing: 0) {
                    WaitingWire(names: session.book.enabled ? session.book.people.map(\.name) : [],
                                beat: greeting, clearance: gap)
                        .frame(height: heading - windowBarHeight)
                    Text(title)
                        .font(.display(short ? 30 : 38, weight: .bold)).tracking(Language.korean ? -0.9 : -0.55)
                        .multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                    Text(detail).font(.system(size: short ? 14 : 16, weight: .medium))
                        .multilineTextAlignment(.center).lineSpacing(4).foregroundStyle(Color.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 660)
                        .padding(.horizontal, 25).padding(.top, short ? 7 : 11)
                    if idle {
                        InputChoices(session: session, short: short).padding(.top, alert || short ? 18 : 30)
                        if let advice {
                            Label(advice, systemImage: "exclamationmark.triangle.fill")
                                .font(.system(size: 13, weight: .medium)).lineSpacing(2)
                                .foregroundStyle(Color.caution).multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 640)
                                .padding(.horizontal, 24).padding(.top, 12)
                        }
                    }
                    MeetingProblem(session: session).frame(maxWidth: 760)
                    if idle && session.error.isEmpty && !session.recovered.isEmpty {
                        Label(session.recovered, systemImage: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .medium)).foregroundStyle(Color.leaf).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 24).padding(.top, 12)
                    }
                    if idle {
                        startButton.padding(.top, alert || short ? 16 : 27)
                        Spacer(minLength: short ? 6 : 16)
                        LocalOnly(expanded: true).padding(.bottom, short ? 12 : 22)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: area.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(alignment: .top) {
                Sky().frame(height: (heading - gap) * 1.58).offset(y: -windowBarHeight)
            }
            .animation(still ? nil : .easeInOut(duration: 0.32), value: idle)
        }
        .onAppear { session.refreshInputs() }
        .onChange(of: session.phase) { _, phase in
            if phase == .live && !still { greeting += 1 }
        }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
            if session.phase == .idle { session.refreshInputs() }
        }
    }

    private var startButton: some View {
        Button { session.start() } label: {
            HStack(spacing: 11) {
                Image(systemName: "mic.fill").font(.system(size: 19, weight: .medium))
                Text(L("회의 시작", "Start Meeting"))
                Text("⌘R").font(.display(12, weight: .semibold)).padding(.horizontal, 7).frame(height: 23)
                    .background(Color.onPine.opacity(0.15), in: RoundedRectangle(cornerRadius: 7))
                    .padding(.leading, 7).accessibilityHidden(true)
            }
        }
        .buttonStyle(Action(large: true))
        .onHover { over in
            if over && !still { greeting += 1 }
        }
        .accessibilityLabel(L("회의 시작", "Start Meeting"))
        .help(L("회의 시작 ⌘R", "Start meeting ⌘R"))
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
        default: return L("마이크를 가운데 놓고, 참석자에게 녹음 사실을 알려 주세요.",
                          "Center the mic on the table and let everyone know you’re recording.")
        }
    }
}

private struct InputChoices: View {
    @ObservedObject var session: Session
    let short: Bool
    @Environment(\.windowLayout) private var layout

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
                Choice(symbol: "mic.fill", tint: .leaf, label: L("마이크", "Microphone"), value: mic, short: short)
            }
            .help(mic).frame(maxWidth: 302)
            Rule(vertical: true).frame(height: 32)
            Menu {
                Picker(L("회의 언어", "Spoken language"), selection: $session.language) {
                    Text(SpeechLanguage.name(SpeechLanguage.auto)).tag(SpeechLanguage.auto)
                    Divider()
                    ForEach(SpeechLanguage.codes, id: \.self) { Text(SpeechLanguage.name($0)).tag($0) }
                }.pickerStyle(.inline).labelsHidden()
            } label: {
                Choice(symbol: "globe", tint: .speaker("s1"), label: L("회의 언어", "Language"),
                       value: SpeechLanguage.name(session.language), short: short)
            }.frame(width: layout.narrow ? 155 : 180)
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
                Choice(symbol: "person.2.fill", tint: .speaker("s3"), label: L("최대 인원", "Max people"),
                       value: session.limit == 0 ? L("자동", "Auto") : L("\(session.limit)명", "\(session.limit)"), short: short)
            }.frame(width: layout.narrow ? 144 : 175)
                .help(L("참석 인원의 상한을 아는 경우에만 바꾸세요.", "Change this only if you know the most people who will attend."))
        }
        .menuStyle(.button).menuIndicator(.hidden).buttonStyle(.plain)
        .padding(6).frame(maxWidth: 671).modifier(Surface(radius: 24, floating: true)).padding(.horizontal, 18)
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
    let tint: Color
    let label: String
    let value: String
    let short: Bool
    @ViewState private var hovered = false
    @Environment(\.windowLayout) private var layout
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let side: CGFloat = layout.narrow ? 29 : 38
        HStack(spacing: layout.narrow ? 6 : 10) {
            Image(systemName: symbol).font(.system(size: side * 0.46, weight: .medium))
                .foregroundStyle(tint).frame(width: side, height: side)
                .background(tint.opacity(hovered ? 0.16 : 0.09), in: Circle()).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(label).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.secondaryInk)
                    .lineLimit(1).minimumScaleFactor(0.9)
                Text(value).font(.system(size: layout.narrow ? 14 : 15, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.88).truncationMode(.middle)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .semibold))
                .foregroundStyle(hovered ? tint : Color.secondaryInk).accessibilityHidden(true)
        }
        .padding(.horizontal, layout.narrow ? 8 : 16).frame(height: short ? 50 : 61).frame(maxWidth: .infinity)
        .background(hovered ? tint.opacity(0.06) : .clear, in: RoundedRectangle(cornerRadius: 18))
        .contentShape(Rectangle()).onHover { hovered = $0 }
        .animation(still ? nil : .easeOut(duration: 0.14), value: hovered)
        .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityValue(value)
    }
}
