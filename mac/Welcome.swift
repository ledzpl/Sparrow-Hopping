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
            let short = height < (idle ? 640 : 540) || (alert && height < 710)
            // Keep the wire clear of the heading even with five name labels.
            // Only the vertical rhythm changes in a short window.
            let reserved: CGFloat = (idle ? (short ? 256 : 313) : 141) + (alert ? 47 : 0)
            let heading = max(202, min(height * (idle ? 0.50 : 0.59), height - reserved))
            let gap: CGFloat = min(112, max(51, height * 0.098))

            ScrollView {
                VStack(spacing: 0) {
                    WaitingWire(names: session.book.enabled ? session.book.people.map(\.name) : [],
                                beat: greeting, clearance: gap)
                        .frame(height: heading - windowBarHeight)
                    Text(title)
                        .font(.display(short ? 30 : 38)).tracking(Language.korean ? -1.05 : -0.6)
                        .multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                        .contentTransition(.opacity).animation(still ? nil : .easeInOut(duration: 0.3), value: title)
                    Text(detail).font(.system(size: short ? 14 : 16, weight: .regular))
                        .multilineTextAlignment(.center).lineSpacing(4).foregroundStyle(Color.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 660)
                        .padding(.horizontal, 24).padding(.top, short ? 6 : 9)
                        .contentTransition(.opacity).animation(still ? nil : .easeInOut(duration: 0.3), value: detail)
                    if idle {
                        InputChoices(session: session, short: short)
                            .padding(short ? 5 : 7)
                            .frame(maxWidth: 680)
                            .modifier(Surface(radius: short ? 21 : 25, floating: true))
                            .padding(.horizontal, 20).padding(.top, short ? 16 : 26)
                        if let advice, session.error.isEmpty {
                            Label(advice, systemImage: "exclamationmark.triangle.fill")
                                .font(.system(size: 13, weight: .medium)).lineSpacing(2)
                                .foregroundStyle(Color.caution).multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 640)
                                .padding(.horizontal, 24).padding(.top, 12)
                        }
                    }
                    MeetingProblem(session: session).frame(maxWidth: 760)
                    if session.phase == .live && session.error.isEmpty && watched && !still {
                        ListeningWater(clock: session.clock)
                            .frame(width: short ? 230 : 286, height: short ? 54 : 68)
                            .padding(.top, short ? 18 : 25)
                    }
                    if idle && session.error.isEmpty && !session.recovered.isEmpty {
                        Label(session.recovered, systemImage: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .medium)).foregroundStyle(Color.leaf).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 24).padding(.top, 12)
                    }
                    if idle {
                        startButton.padding(.top, !session.error.isEmpty ? 3 : short ? 16 : 24)
                        Spacer(minLength: short ? 8 : 14)
                        LocalOnly(expanded: true)
                    }
                }
                .padding(.bottom, short ? 8 : 18)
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

    private var startButton: some View {
        Button { session.start() } label: {
            HStack(spacing: 12) {
                Image(systemName: "waveform").font(.system(size: 21, weight: .semibold))
                    .symbolEffect(.variableColor.iterative, options: .repeating, isActive: inviting && watched && !still)
                Text(L("회의 시작", "Start Meeting"))
                shortcut
            }
        }
        .buttonStyle(Action(large: true)).fixedSize()
        .onHover { over in
            if over && !still { greeting += 1 }
            inviting = over && !still
        }
        .accessibilityLabel(L("회의 시작", "Start Meeting"))
        .help(L("회의 시작 ⌘R", "Start meeting ⌘R"))
    }

    private var shortcut: some View {
        Text("⌘R").font(.display(13, weight: .semibold)).padding(.horizontal, 7).frame(height: 24)
            .background(Color.onPine.opacity(0.15), in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.onPine.opacity(0.15)))
            .padding(.leading, 3).accessibilityHidden(true)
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
        default: return L("마이크를 가운데에 놓고 모두에게 녹음 사실을 알려 주세요.",
                          "Center the mic on the table and let everyone know you’re recording.")
        }
    }
}

/// Until the first words arrive, let each half-second of sound spread across
/// the lake. The recording clock supplies both the energy and the motion.
private struct ListeningWater: View {
    @ObservedObject var clock: Clock

    var body: some View {
        Canvas { context, size in
            let samples = clock.meter
            guard !samples.isEmpty else { return }
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let phase = Double(clock.elapsed % 500) / 500
            for i in 0..<5 {
                let age = (Double(i) + phase) / 5
                let index = Int((1 - age) * Double(samples.count - 1))
                let sound = samples[max(0, index - 2)...min(samples.count - 1, index + 2)]
                let level = min(1, sound.reduce(0, +) * 1.7 / Double(sound.count))
                guard level > 0.02 else { continue }
                let r = 0.09 + 0.9 * age
                let x = center.x * r, y = center.y * r
                let wave = Path(ellipseIn: CGRect(x: center.x - x, y: center.y - y, width: 2 * x, height: 2 * y))
                let strength = level * pow(1 - age, 1.3) * min(1, age * 12)
                let color = Color.leaf.opacity(strength)
                context.stroke(wave, with: .linearGradient(Gradient(colors: [
                    color.opacity(0.28), color, color.opacity(0.38), color, color.opacity(0.28)
                ]), startPoint: .init(x: 0, y: center.y - y), endPoint: .init(x: 0, y: center.y + y)),
                               lineWidth: 0.8 + level)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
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
                Choice(symbol: session.input == nil ? "mic.slash.fill" : "mic.fill", tint: session.inputAdvice == nil ? .leaf : .caution,
                       label: L("마이크", "Microphone"), value: mic, short: short, narrowValue: deviceName)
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
            }.frame(width: layout.narrow ? 145 : 178)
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
            }.frame(width: layout.narrow ? 134 : 165)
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

    // The field already says “Microphone”. Leave the model visible in Split
    // View, with the full system name available in the menu and VoiceOver.
    private var deviceName: String {
        let name = mic
        for suffix in [" Microphone", " 마이크"] where name.hasSuffix(suffix) && name.count > suffix.count {
            return String(name.dropLast(suffix.count))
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
    var narrowValue: String?
    @ViewState private var hovered = false
    @Environment(\.windowLayout) private var layout
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.onScreen) private var onScreen

    var body: some View {
        HStack(spacing: layout.narrow ? 7 : 11) {
            Image(systemName: symbol)
                .font(.system(size: layout.narrow ? 16 : 18, weight: .medium))
                .symbolRenderingMode(.hierarchical).foregroundStyle(tint)
                .frame(width: layout.narrow ? 30 : 37, height: layout.narrow ? 30 : 37)
                .background(tint.opacity(hovered ? 0.16 : 0.105), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(label).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.secondaryInk)
                    .lineLimit(1).minimumScaleFactor(0.9)
                Text(layout.narrow ? narrowValue ?? value : value).font(.system(size: layout.narrow ? 14 : 15, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.86).truncationMode(.middle)
                    .contentTransition(.opacity).animation(still || !onScreen ? nil : .easeInOut(duration: 0.18), value: value)
            }.frame(maxWidth: .infinity, alignment: .leading)
            // A choice among a few, as in a pop-up button.
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .semibold))
                .foregroundStyle(hovered ? tint : Color.secondaryInk).accessibilityHidden(true)
        }
        .padding(.horizontal, layout.narrow ? 9 : 14).frame(height: short ? 50 : 60)
        .background(hovered ? tint.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(Rectangle()).onHover { hovered = $0 }
        .animation(still ? nil : .easeOut(duration: 0.14), value: hovered)
        .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityValue(value)
    }
}
