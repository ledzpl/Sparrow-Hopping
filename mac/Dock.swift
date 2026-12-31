import SwiftUI

/// Time, sound level and the one thing to do next, below the last visible line.
struct Dock: View {
    @ObservedObject var session: Session
    @Binding var follow: Bool
    @Environment(\.windowLayout) private var layout
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.onScreen) private var onScreen

    var body: some View {
        HStack(spacing: layout.narrow ? 10 : 18) {
            if session.phase == .finished && session.hasRecording {
                PlayerBar(session: session, player: session.player, savedState: state, note: footnote)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Elapsed(clock: session.clock)
                    HStack(spacing: 5) {
                        if session.phase == .live { Pulse() }
                        if session.phase == .finished && session.keeping == .saved {
                            Image(systemName: "lock.fill").font(.system(size: 10)).foregroundStyle(Color.leaf)
                        }
                        Text(state).foregroundStyle(session.phase == .live ? Color.stopRed : Color.secondaryInk)
                    }.font(.system(size: 12, weight: .medium))
                }.fixedSize().accessibilityElement(children: .combine)
                Rule(vertical: true).frame(height: 40)
                middle.frame(maxWidth: .infinity, alignment: .leading)
            }
            controls.fixedSize()
        }
        .padding(.leading, layout.narrow ? 14 : 20).padding(.trailing, layout.narrow ? 12 : 16).padding(.vertical, 11)
        .frame(minHeight: layout.short ? 71 : 82).frame(maxWidth: 888)
        .modifier(Surface(radius: layout.short ? 23 : 27, floating: true))
        .padding(.horizontal, layout.narrow ? 12 : 32).padding(.top, 8).padding(.bottom, layout.short ? 12 : 18)
        // One dock for the whole meeting. Only what it holds changes.
        .animation(still || !onScreen ? nil : .smooth(duration: 0.3), value: session.phase)
    }

    private var state: String {
        switch session.phase {
        case .live: return L("녹음 중", "Recording")
        case .loading: return L("준비 중", "Preparing")
        case .finishing: return L("최종 분석 중", "Final analysis")
        case .finished: return keptState
        default: return L("마이크 꺼짐", "Mic off")
        }
    }

    private var keptState: String {
        switch session.keeping {
        case .none: return L("회의 종료", "Ended")
        case .saving: return L("암호화해 저장 중", "Encrypting…")
        case .saved: return L("암호화해 저장됨", "Encrypted")
        case .failed: return L("저장되지 않음", "Not saved")
        }
    }

    @ViewBuilder private var middle: some View {
        switch session.phase {
        case .live:
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 14) {
                    Meter(clock: session.clock)
                    if !session.meeting.rows.isEmpty {
                        Toggle(isOn: $follow) {
                            Label(follow ? L("실시간 보기", "Following live") : L("최신 발언으로", "Follow latest"),
                                  systemImage: follow ? "arrow.down.circle.fill" : "arrow.down.to.line")
                        }
                        .toggleStyle(FollowStyle()).fixedSize()
                        .help(follow ? L("최신 발언 따라가기 중단", "Stop following latest") : L("최신 발언으로 이동", "Jump to the latest remark")).accessibilityLabel(L("최신 발언 따라가기", "Follow latest"))
                    }
                }
                LiveNote(session: session, clock: session.clock)
            }
        case .finishing:
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 12) {
                    ProgressView(value: session.progress).progressViewStyle(AnalysisProgress())
                        .accessibilityLabel(L("최종 분석 진행률", "Final analysis progress"))
                        .animation(still || !onScreen ? nil : .smooth(duration: 0.35), value: session.progress)
                    Text("\(Int(session.progress * 100))%").font(.display(13, weight: .semibold)).monospacedDigit()
                        .contentTransition(.numericText(value: session.progress))
                        .animation(still || !onScreen ? nil : .snappy(duration: 0.3), value: Int(session.progress * 100))
                }
                Note(text: session.notice.isEmpty ? L("전체 녹음을 다시 듣고 있습니다.", "Listening to the whole recording again.") : session.notice)
            }
        default: Note(text: footnote)
        }
    }

    private var footnote: String {
        if session.book.saveFailed { return L("목소리를 저장하지 못했습니다. 저장 공간과 폴더 접근 권한을 확인해 주세요.", "Couldn't save the voice. Check free space and folder permissions.") }
        if !session.notice.isEmpty { return session.notice }
        if session.phase == .loading { return session.input?.name ?? L("기본 마이크", "Default microphone") }
        if session.phase == .finished, let recording = session.recording, recording.incomplete {
            let until = timestamp(recording.milliseconds)
            return L("저장 공간이 부족해 녹음은 \(until)까지만 남았습니다.", "Storage ran out, so the recording stops at \(until).")
        }
        let edit = layout.narrow && session.hasRecording ? "" :
            L("이름을 눌러 화자를, 연필을 눌러 내용을 고치세요.", "Click a name to rename a speaker or a pencil to edit text.")
        return session.meeting.rows.isEmpty ? "" : session.voiceNote ?? edit
    }

    @ViewBuilder private var controls: some View {
        switch session.phase {
        case .live:
            Button { session.stop() } label: {
                Label(L("회의 종료", "End Meeting"), systemImage: "stop.fill")
            }.buttonStyle(Action(recording: true))
                .help(L("녹음 종료 ⌘.", "Stop recording ⌘."))
        case .loading:
            HStack(spacing: 14) {
                ProgressView().controlSize(.small)
                Button(L("준비 취소", "Cancel")) { session.reset() }.buttonStyle(Outline())
            }.padding(.trailing, 6)
        case .finishing:
            Button(L("실시간 기록으로 마치기", "Finish with Live Text")) { session.finishNow() }.buttonStyle(Outline())
                .help(L("최종 분석을 멈추고 지금 보이는 전문을 씁니다. 화자와 문장이 덜 정확할 수 있습니다.", "Stops the final analysis and keeps the text shown now. Speakers and words may be less accurate."))
                .padding(.trailing, 6)
        default:
            HStack(spacing: 8) {
                if session.opened {
                    Button { session.closeOpened() } label: {
                        Label(L("목록으로", "All Meetings"), systemImage: "chevron.left")
                    }.buttonStyle(Action()).help(L("회의록 보기 ⌘L", "Show meetings ⌘L"))
                } else {
                    Button { session.reset() } label: {
                        Label(L("새 회의", "New Meeting"), systemImage: "plus")
                    }.buttonStyle(Action()).disabled(session.keepingAudio)
                        .help(L("새 회의 ⌘N", "New meeting ⌘N"))
                }
            }
        }
    }
}

private struct AnalysisProgress: ProgressViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        GeometryReader { area in
            let fraction = min(1, max(0, configuration.fractionCompleted ?? 0))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.subtle)
                Capsule().fill(Color.leaf.gradient).frame(width: area.size.width * fraction)
            }
        }.frame(height: 8)
    }
}

/// Playback has one time axis. The current position and the duration sit
/// either side of a real system slider, usable even before the first Play.
struct PlayerBar: View {
    @ObservedObject var session: Session
    @ObservedObject var player: Player
    let savedState: String
    let note: String
    @Environment(\.windowLayout) private var layout

    private var duration: Double {
        if player.length > 0 { return player.length }
        let audio = session.recording
        let milliseconds = audio?.incomplete == true ? audio?.milliseconds : session.elapsed
        return max(0.1, Double(milliseconds ?? session.elapsed) / 1_000)
    }

    var body: some View {
        let limit = duration
        HStack(spacing: layout.narrow ? 10 : 19) {
            HStack(spacing: layout.narrow ? 1 : 6) {
                skip(-10, limit)
                Button { session.togglePlayback() } label: {
                    Group {
                        if player.loading {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: player.playing ? "pause.fill" : "play.fill")
                                .font(.system(size: 17, weight: .semibold))
                                .contentTransition(.symbolEffect(.replace))
                                .offset(x: player.playing ? 0 : 1)
                        }
                    }
                }
                .buttonStyle(RoundAction())
                .accessibilityLabel(player.playing ? L("일시 정지", "Pause") : L("녹음 재생", "Play recording"))
                .help(player.playing ? L("일시 정지 ⌘P", "Pause ⌘P") : L("녹음 재생 ⌘P", "Play recording ⌘P"))
                skip(10, limit)
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 10) {
                    Text(timestamp(Int(player.time * 1000))).foregroundStyle(Color.ink).fixedSize()
                    Slider(value: Binding(get: { min(player.time, limit) }, set: { player.seek($0) }), in: 0...limit)
                        .controlSize(.regular).tint(Color.leaf)
                        .accessibilityLabel(L("재생 위치", "Playback position"))
                        .accessibilityValue(timestamp(Int(player.time * 1000)))
                    Text(timestamp(Int(limit * 1000))).foregroundStyle(Color.secondaryInk).fixedSize()
                }
                .font(.display(13, weight: .semibold)).monospacedDigit()
                HStack(spacing: 9) {
                    if session.keeping == .saved {
                        Label(savedState, systemImage: "lock.fill").foregroundStyle(Color.leaf).fixedSize()
                    } else if session.keeping != .none {
                        Text(savedState).foregroundStyle(session.keeping == .failed ? Color.stopRed : Color.secondaryInk)
                    }
                    if !note.isEmpty { Note(text: note) }
                }.font(.system(size: 12, weight: .medium))
            }
        }.disabled(player.loading)
    }

    private func skip(_ seconds: Int, _ limit: Double) -> some View {
        let back = seconds < 0
        let label = back ? L("10초 뒤로", "Back 10 seconds") : L("10초 앞으로", "Forward 10 seconds")
        return Button {
            player.seek(min(limit, max(0, player.time + Double(seconds))))
        } label: {
            Image(systemName: back ? "gobackward.10" : "goforward.10")
                .font(.system(size: 19, weight: .medium))
                .frame(width: 34, height: 34)
        }.buttonStyle(Quiet()).disabled(back ? player.time <= 0 : player.time >= limit - 0.05)
            .accessibilityLabel(label).help(label)
    }
}

struct Note: View {
    let text: String
    var color: Color = .secondaryInk
    var body: some View {
        Text(text).font(.system(size: 12)).lineSpacing(2).foregroundStyle(color).help(text)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct FollowStyle: ToggleStyle {
    @Environment(\.windowLayout) private var layout
    @Environment(\.accessibilityReduceMotion) private var still
    @ViewState private var hovered = false
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Group {
                if layout.narrow { configuration.label.labelStyle(.iconOnly) }
                else { configuration.label }
            }.font(.system(size: layout.narrow ? 15 : 12, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(configuration.isOn ? Color.leaf : Color.onPine)
                .padding(.horizontal, layout.narrow ? 8 : 11).frame(height: 30)
                .background(configuration.isOn ? Color.leaf.opacity(hovered ? 0.15 : 0.09) : Color.pine,
                            in: Capsule())
                .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hovered = $0 }
            .animation(still ? nil : .snappy(duration: 0.22), value: configuration.isOn)
    }
}

// Only views observing the clock redraw with every microphone buffer.

private struct Elapsed: View {
    @ObservedObject var clock: Clock
    @Environment(\.windowLayout) private var layout
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.watched) private var watched
    var body: some View {
        let seconds = clock.elapsed / 1_000
        Text(timestamp(clock.elapsed)).font(.display(layout.narrow ? 21 : 25, weight: .semibold))
            .monospacedDigit().contentTransition(.numericText(value: Double(seconds)))
            .animation(still || !watched ? nil : .snappy(duration: 0.22), value: seconds)
    }
}

private struct Meter: View {
    @ObservedObject var clock: Clock
    var body: some View {
        Canvas { context, size in
            let samples = clock.meter
            guard !samples.isEmpty else { return }
            // Fit the same interval of real input to the available width.
            // Interpolate rather than stretch the individual bars on wide windows.
            let count = max(2, Int(size.width / 4.5))
            let step = size.width / CGFloat(count)
            let width = min(3, step * 0.61)
            for i in 0..<count {
                let fraction = Double(i) / Double(count - 1)
                let position = fraction * Double(samples.count - 1)
                let index = Int(position)
                let a = samples[index], b = samples[min(index + 1, samples.count - 1)]
                let level = max(0, min(1, a + (b - a) * (position - Double(index))))
                let h = width + level * (size.height - width)
                let x = (CGFloat(i) + 0.5) * step
                let bar = CGRect(x: x - width / 2, y: (size.height - h) / 2, width: width, height: h)
                let color: Color = level > 0.95 ? .stopRed : .leaf
                let opacity = level > 0.95 ? 1 : (0.44 + 0.56 * fraction) * min(1, 0.4 + level * 1.75)
                context.fill(Path(roundedRect: bar, cornerRadius: width / 2),
                             with: .color(color.opacity(opacity)))
            }
        }.frame(height: 28)
            .accessibilityElement().accessibilityLabel(L("마이크 입력 세기", "Microphone input level"))
            .accessibilityValue("\(Int((clock.meter.last ?? 0) * 100))%")
    }
}

private struct LiveNote: View {
    @ObservedObject var session: Session
    @ObservedObject var clock: Clock
    @Environment(\.windowLayout) private var layout

    var body: some View {
        if let message {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    microphone
                    guidance(message)
                }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 4) {
                    microphone
                    guidance(message)
                }
            }
        } else {
            HStack(spacing: 10) {
                microphone
                Spacer(minLength: 0)
                if !layout.narrow {
                    Note(text: L("최근 발언과 화자는 바뀔 수 있습니다.", "Recent words and speakers may change."))
                        .frame(maxWidth: 242, alignment: .trailing).multilineTextAlignment(.trailing)
                }
            }
        }
    }

    /// A change of microphone or a problem with the sound needs more
    /// prominence than the usual note about the transcript.
    @ViewBuilder private func guidance(_ message: (text: String, warning: Bool)) -> some View {
        if !message.warning {
            Note(text: message.text)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11)).foregroundStyle(Color.caution).accessibilityHidden(true)
                Note(text: message.text, color: .caution)
            }
        }
    }

    @ViewBuilder private var microphone: some View {
        if !session.micName.isEmpty {
            Label(session.micName, systemImage: "mic.fill").lineLimit(1).truncationMode(.middle)
                .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.secondaryInk).help(session.micName)
        }
    }

    private var message: (text: String, warning: Bool)? {
        let delay = max(0, clock.elapsed - session.through) / 1000
        let text: String
        if !session.missingParts.isEmpty { text = L("녹음은 계속되지만 중간 저장에 실패했습니다. 회의를 마칠 때까지 앱을 끄지 마세요.", "Still recording, but saving along the way failed. Keep the app open until the meeting ends.") }
        else if session.lowSpace { text = L("저장 공간이 1 GB보다 적습니다. 공간이 없으면 녹음이 멈춥니다.", "Less than 1 GB is free. Recording stops when storage is full.") }
        else if !session.notice.isEmpty { text = session.notice }
        else if !session.standIn.isEmpty { text = session.standIn }
        else if let advice = session.soundAdvice { text = advice }
        else if delay >= 12 && session.liveText != .preparing {
            text = L("약 \(delay)초 전까지 처리했습니다. 종료 후 전체 녹음을 다시 확인합니다.", "Processed up to about \(delay) seconds ago. The full recording is checked again at the end.")
        } else {
            return session.voiceNote.map { ($0, false) }
        }
        return (text, true)
    }
}

struct ExportMenu: View {
    @Environment(\.windowLayout) private var layout
    @ObservedObject var session: Session
    var body: some View {
        Menu {
            if !session.meeting.rows.isEmpty { Button(L("전문 (TXT)", "Transcript (TXT)")) { session.save() } }
            if session.hasRecording { Button(L("녹음 (M4A)", "Recording (M4A)")) { session.saveRecording() } }
        } label: {
            Label(session.exporting ? L("내보내는 중…", "Exporting…") : L("내보내기", "Export"), systemImage: "square.and.arrow.up")
        }.menuStyle(.button).menuIndicator(.hidden).buttonStyle(BarButton(iconOnly: layout.narrow, grouped: true)).disabled(session.exporting)
            .help(L("다른 곳에서 쓸 파일 만들기. 암호화되지 않습니다.", "Export unencrypted files for use elsewhere."))

    }
}
