import SwiftUI

/// Time, sound level and the one thing to do next, floating over the page.
struct Dock: View {
    @ObservedObject var session: Session
    @Binding var follow: Bool

    var body: some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 1) {
                Elapsed(clock: session.clock)
                HStack(spacing: 6) {
                    if session.phase == .live { Circle().fill(Color.recordRed).frame(width: 7, height: 7) }
                    if session.phase == .finished && session.keeping == .saved {
                        Image(systemName: "lock.fill").font(.system(size: 10)).foregroundStyle(Color.leaf)
                    }
                    Text(state).foregroundStyle(session.phase == .live ? Color.stopRed : Color.secondaryInk)
                }.font(.system(size: 12, weight: .medium))
            }.fixedSize().frame(minWidth: 112, alignment: .leading).accessibilityElement(children: .combine)
            middle.frame(maxWidth: .infinity, alignment: .leading)
            controls.fixedSize()
        }
        .padding(.leading, 24).padding(.trailing, 14).frame(height: 76).frame(maxWidth: 852)
        .background {
            RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.panel)
                .shadow(color: .black.opacity(0.13), radius: 16, y: 5)
        }
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color.subtle.opacity(0.8), lineWidth: 1))
        .padding(.horizontal, 24).padding(.bottom, 18)
    }

    private var state: String {
        switch session.phase {
        case .live: return L("녹음 중", "Recording")
        case .loading: return L("준비 중", "Preparing")
        case .finishing: return L("최종 분석 중", "Final analysis")
        case .finished: return session.trial ? L("시험 종료", "Test ended") : keptState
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
                HStack(spacing: 16) {
                    Meter(clock: session.clock)
                    if !session.meeting.rows.isEmpty {
                        Toggle(L("최신 발언 따라가기", "Follow latest"), isOn: $follow)
                            .toggleStyle(.checkbox).font(.system(size: 12)).fixedSize()
                    }
                }
                LiveNote(session: session, clock: session.clock)
            }
        case .finishing:
            VStack(alignment: .leading, spacing: 7) {
                ProgressView(value: session.progress).progressViewStyle(.linear).tint(Color.leaf).frame(maxWidth: 300)
                    .accessibilityLabel(L("최종 분석 진행률", "Final analysis progress"))
                Note(text: session.notice.isEmpty ? L("전체 녹음을 다시 듣고 있습니다.", "Listening to the whole recording again.") : session.notice)
            }
        case .finished where session.hasRecording:
            VStack(alignment: .leading, spacing: 3) {
                PlayerBar(session: session, player: session.player)
                if !footnote.isEmpty { Note(text: footnote).lineLimit(1) }
            }
        default: Note(text: footnote)
        }
    }

    private var footnote: String {
        if session.book.saveFailed { return L("목소리를 저장하지 못했습니다. 저장 공간과 폴더 접근 권한을 확인해 주세요.", "Couldn't save the voice. Check free space and folder permissions.") }
        if !session.notice.isEmpty { return session.notice }
        if session.trial, session.phase == .finished, let advice = session.soundAdvice { return advice }
        if session.phase == .loading { return session.status }
        if session.phase == .finished, let recording = session.recording, recording.incomplete {
            let until = timestamp(recording.milliseconds)
            return L("저장 공간이 부족해 녹음은 \(until)까지만 남았습니다.", "Storage ran out, so the recording stops at \(until).")
        }
        let edit = L("참새를 눌러 이름을, 연필을 눌러 내용을 고치세요.", "Click a sparrow to edit a name, or a pencil to edit text.")
        return session.meeting.rows.isEmpty ? "" : session.voiceNote ?? edit
    }

    @ViewBuilder private var controls: some View {
        switch session.phase {
        case .live:
            Button { session.stop() } label: {
                Label(session.trial ? L("시험 종료", "End Test") : L("회의 종료", "End Meeting"), systemImage: "stop.fill")
            }.buttonStyle(Action(recording: true)).keyboardShortcut(".", modifiers: .command)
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
        case .example:
            Button(L("예시 닫기", "Close Example")) { session.reset() }.buttonStyle(Action())
        default:
            HStack(spacing: 8) {
                if session.hasRecording || !session.meeting.rows.isEmpty {
                    Menu {
                        if !session.meeting.rows.isEmpty { Button(L("전문 (TXT)", "Transcript (TXT)")) { session.save() } }
                        if session.hasRecording { Button(L("녹음 (M4A)", "Recording (M4A)")) { session.saveRecording() } }
                    } label: {
                        Text(session.exporting ? L("내보내는 중…", "Exporting…") : L("내보내기", "Export"))
                    }.menuStyle(.button).buttonStyle(Outline()).disabled(session.exporting)
                        .help(L("다른 곳에서 쓸 파일 만들기. 암호화되지 않습니다.", "Make files to use elsewhere. They are not encrypted."))
                        .background {
                            // Shortcuts inside a closed menu do not fire.
                            Group {
                                Button("") { session.save() }.keyboardShortcut("s", modifiers: .command)
                                Button("") { session.saveRecording() }.keyboardShortcut("s", modifiers: [.command, .shift])
                            }.opacity(0).accessibilityHidden(true)
                        }
                }
                if session.opened {
                    Button(L("목록으로", "All Meetings")) { session.closeOpened() }.buttonStyle(Action())
                        .keyboardShortcut("l", modifiers: .command)
                } else {
                    Button(session.trial ? L("시험 기록 닫기", "Close Test") : L("새 회의", "New Meeting")) { session.reset() }
                        .buttonStyle(Action()).keyboardShortcut("n", modifiers: .command).disabled(session.keepingAudio)
                }
            }
        }
    }
}

struct PlayerBar: View {
    @ObservedObject var session: Session
    @ObservedObject var player: Player

    var body: some View {
        HStack(spacing: 10) {
            Button { session.togglePlayback() } label: {
                Group {
                    if player.loading { ProgressView().controlSize(.small) } else {
                        Image(systemName: player.playing ? "pause.fill" : "play.fill").font(.system(size: 14))
                    }
                }.frame(width: 32, height: 32).background(Color.ink.opacity(0.07), in: Circle()).contentShape(Circle())
            }.buttonStyle(.plain).keyboardShortcut("p", modifiers: .command)
                .accessibilityLabel(player.playing ? L("일시 정지", "Pause") : L("녹음 재생", "Play recording"))
                .help(player.playing ? L("일시 정지 ⌘P", "Pause ⌘P") : L("녹음 재생 ⌘P", "Play recording ⌘P"))
            Slider(value: Binding(get: { player.time }, set: { player.seek($0) }), in: 0...max(player.length, 1))
                .controlSize(.small).tint(Color.leaf).disabled(player.length == 0)
                .accessibilityLabel(L("재생 위치", "Playback position"))
            Text(timestamp(Int(player.time * 1000))).font(.system(size: 12)).monospacedDigit()
                .foregroundStyle(Color.secondaryInk).fixedSize()
        }.frame(maxWidth: 320)
    }
}

struct Note: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 12)).foregroundStyle(Color.secondaryInk).lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// Only these three are drawn again with every microphone buffer.

private struct Elapsed: View {
    @ObservedObject var clock: Clock
    var body: some View {
        Text(timestamp(clock.elapsed)).font(.system(size: 25, weight: .semibold, design: .rounded)).monospacedDigit()
    }
}

private struct Meter: View {
    @ObservedObject var clock: Clock
    var body: some View {
        Canvas { context, size in
            for (i, level) in clock.meter.enumerated() {
                let h = 3 + level * 23
                context.fill(Path(roundedRect: CGRect(x: CGFloat(i) * 6, y: (size.height - h) / 2, width: 3, height: h), cornerRadius: 1.5),
                             with: .color(.ink))
            }
        }.frame(width: 201, height: 26)
            .accessibilityElement().accessibilityLabel(L("마이크 입력 세기", "Microphone input level"))
            .accessibilityValue("\(Int((clock.meter.last ?? 0) * 100))%")
    }
}

private struct LiveNote: View {
    @ObservedObject var session: Session
    @ObservedObject var clock: Clock
    var body: some View {
        let delay = max(0, clock.elapsed - session.through) / 1000
        Note(text: !session.notice.isEmpty ? session.notice
             : session.soundAdvice != nil ? session.soundAdvice!
             : session.trial ? L("시험 녹음은 15초 후 자동으로 끝납니다.", "The test recording ends by itself after 15 seconds.")
             : delay >= 12 ? L("약 \(delay)초 전까지 처리했습니다. 종료 후 전체 녹음을 다시 확인합니다.", "Processed up to about \(delay) seconds ago. The full recording is checked again at the end.")
             : session.voiceNote ?? L("최근 발언과 화자는 분석 중에 바뀔 수 있습니다.", "Recent words and speakers may change during analysis."))
            .help(session.micName)
    }
}
