import SwiftUI

/// Kept in one view while models load and the first few seconds are transcribed.
struct Welcome: View {
    @ObservedObject var session: Session
    @ViewState private var greeting = 0
    @ViewState private var greeted = false
    @ViewState private var inviting = false
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.watched) private var watched

    var body: some View {
        GeometryReader { area in
            let idle = session.phase == .idle
            let advice = idle ? session.inputAdvice : nil
            let alert = !session.error.isEmpty || !session.recovered.isEmpty || advice != nil
            let height = area.size.height + windowBarHeight
            // Allow an extra row for Start when the window is too narrow
            // for a microphone name and all three choices alongside it.
            let stacked = area.size.width < 910
            let short = height < 635
            let controlHeight: CGFloat = stacked ? (short ? 272 : 340) : (short ? 230 : 274)
            let reserved = (idle ? controlHeight : 147) + (alert ? 60 : 0)
            let fraction: CGFloat = idle ? (stacked ? 0.50 : 0.53) : 0.57
            let heading = max(short ? 174 : 216, min(height * fraction, height - reserved))
            let gap: CGFloat = short ? 57 : min(99, height * 0.114)

            ScrollView {
                VStack(spacing: 0) {
                    WaitingWire(names: session.book.enabled ? session.book.people.map(\.name) : [],
                                beat: greeting, clearance: gap)
                        .frame(height: heading - windowBarHeight)
                    Text(title)
                        .font(.display(short ? 29 : 36)).tracking(Language.korean ? -0.85 : -0.45)
                        .multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                        .contentTransition(.opacity).animation(still ? nil : .easeInOut(duration: 0.3), value: title)
                    Text(detail).font(.system(size: short ? 14 : 16))
                        .multilineTextAlignment(.center).lineSpacing(4).foregroundStyle(Color.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 660)
                        .padding(.horizontal, 25).padding(.top, short ? 8 : 12)
                        .contentTransition(.opacity).animation(still ? nil : .easeInOut(duration: 0.3), value: detail)
                    if idle {
                        let controls = stacked ? AnyLayout(VStackLayout(spacing: short ? 10 : 16))
                                               : AnyLayout(HStackLayout(spacing: 9))
                        controls {
                            InputChoices(session: session, short: short)
                            startButton(stacked: stacked)
                        }
                        .padding(stacked && !short ? 14 : 10)
                        .frame(maxWidth: stacked ? 655 : 880)
                        .modifier(Surface(radius: stacked && !short ? 30 : 26, floating: true))
                        .padding(.horizontal, 22).padding(.top, short ? 18 : 34)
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
                        // The promise closes the page, wherever the window ends.
                        Spacer(minLength: short ? 11 : 22)
                        LocalOnly(expanded: true)
                    }
                }
                .padding(.bottom, short ? 10 : 18)
                .frame(maxWidth: .infinity, minHeight: area.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .animation(still ? nil : .easeInOut(duration: 0.32), value: idle)
        }
        .onAppear { session.refreshInputs() }
        .onChange(of: session.phase) { _, phase in
            if phase == .live && !still { greeting += 1 }
            inviting = false
        }
        // One hop along the wire for whoever has just arrived.
        .task(id: watched) {
            guard watched, !greeted, !still else { return }
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            greeted = true
            greeting += 1
        }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
            if session.phase == .idle { session.refreshInputs() }
        }
    }

    private func startButton(stacked: Bool) -> some View {
        Button { session.start() } label: {
            HStack(spacing: 11) {
                Image(systemName: "waveform").font(.system(size: 18, weight: .semibold))
                    .symbolEffect(.variableColor.iterative, options: .repeating, isActive: inviting && watched)
                Text(L("회의 시작", "Start Meeting"))
                if !stacked { shortcut }
            }
            .frame(maxWidth: stacked ? .infinity : nil)
            .overlay(alignment: .trailing) { if stacked { shortcut } }
        }
        .buttonStyle(Action(large: true)).fixedSize(horizontal: !stacked, vertical: true)
        .onHover { over in
            if over && !still { greeting += 1 }
            inviting = over && !still
        }
        .accessibilityLabel(L("회의 시작", "Start Meeting"))
        .help(L("회의 시작 ⌘R", "Start meeting ⌘R"))
    }

    private var shortcut: some View {
        Text("⌘R").font(.display(12, weight: .semibold)).padding(.horizontal, 7).frame(height: 23)
            .background(Color.onPine.opacity(0.15), in: RoundedRectangle(cornerRadius: 7))
            .padding(.leading, 2).accessibilityHidden(true)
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
            .help(mic).frame(maxWidth: .infinity)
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
            }.frame(width: layout.narrow ? 143 : 171)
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
            }.frame(width: layout.narrow ? 138 : 170)
                .help(L("참석 인원의 상한을 아는 경우에만 바꾸세요.", "Change this only if you know the most people who will attend."))
        }
        .menuStyle(.button).menuIndicator(.hidden).buttonStyle(.plain)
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
        HStack(spacing: layout.narrow ? 6 : 9) {
            Image(systemName: symbol)
                .font(.system(size: layout.narrow ? 15 : 17, weight: .medium))
                .symbolRenderingMode(.hierarchical).foregroundStyle(tint)
                .frame(width: layout.narrow ? 28 : 34, height: layout.narrow ? 28 : 34)
                .background(tint.opacity(0.085), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(label).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.secondaryInk)
                    .lineLimit(1).minimumScaleFactor(0.9)
                Text(value).font(.system(size: layout.narrow ? 14 : 15, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.88).truncationMode(.middle)
            }.frame(maxWidth: .infinity, alignment: .leading)
            // A choice among a few, as in a pop-up button.
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .semibold))
                .foregroundStyle(hovered ? tint : Color.secondaryInk).accessibilityHidden(true)
        }
        .padding(.horizontal, layout.narrow ? 9 : 13).frame(height: short ? 50 : 58)
        .background(hovered ? tint.opacity(0.07) : .clear, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .contentShape(Rectangle()).onHover { hovered = $0 }
        .animation(still ? nil : .easeOut(duration: 0.14), value: hovered)
        .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityValue(value)
    }
}
