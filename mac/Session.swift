import AppKit
import AVFoundation
import Combine
import SwiftUI
import UniformTypeIdentifiers

enum Phase {
    case setup, checking, idle, loading, live, finishing, finished, example, library

    var active: Bool { [.loading, .live, .finishing, .checking].contains(self) }
}

/// Changes with every microphone buffer, about 12 times a second. Kept apart from
/// `Session` so the transcript and the birds are not drawn again each time.
final class Clock: ObservableObject {
    static let silence = [Double](repeating: 0, count: 34)
    @Published var elapsed = 0
    @Published var meter = Clock.silence
}

final class Session: ObservableObject {
    @Published var phase: Phase { didSet { stayAwake([.live, .finishing].contains(phase)) } }
    @Published var meeting = Meeting()
    let clock = Clock()
    var elapsed: Int { get { clock.elapsed } set { clock.elapsed = newValue } }
    @Published var through = 0
    /// How far the final pass has read, from 0 to 1.
    @Published var progress = 0.0
    @Published var status = ""
    @Published var error = ""
    @Published var notice = ""
    @Published var limit = 0
    @Published var trial = false
    @Published var micName = ""
    @Published var copied = false
    @Published var permissionMissing = false
    @Published var saved = false
    @Published private(set) var recording: Recording?
    @Published var recordingSaved = false
    @Published private(set) var exporting = false
    @Published var verified = false
    enum Keeping { case none, saving, saved, failed }
    /// Whether this meeting is in the encrypted library.
    @Published private(set) var keeping = Keeping.none
    @Published private(set) var keepingAudio = false
    @Published private(set) var entries: [Library.Entry] = []
    @Published private(set) var kept = 0
    @Published private(set) var listing = false
    /// The meeting on screen came from the library.
    @Published private(set) var opened = false
    private(set) var started: Date?
    let player = Player()
    /// The remark being played.
    @Published private(set) var playingRow: Int?
    private var following: AnyCancellable?
    @Published private(set) var inputs: [InputDevice] = []
    /// Empty for the input in System Settings.
    @Published var inputID = UserDefaults.standard.string(forKey: "input") ?? "" {
        didSet { UserDefaults.standard.set(inputID, forKey: "input") }
    }
    @Published private(set) var sound = SoundCheck.Verdict.listening
    private var lastCheck = SoundCheck()
    private var awake: NSObjectProtocol?
    private let library: Library?
    private var audioKept = false
    private var keepRequest = 0
    private var lastKept = Date.distantPast
    @Published private(set) var book: VoiceBook
    private var voices: [String: Voice] = [:]
    private var meetingID = UUID()
    /// Speakers the user has named or cleared. Recognition leaves them alone.
    private var decided = Set<String>()
    private var remembering = Set<String>()
    private let runtime: Runtime
    private let readInputs: () -> (InputDevice?, [InputDevice])
    private var engine: Engine?
    private var mic: Microphone?
    private var sessionID = UUID()
    /// Something would be lost for good. Without any text, the sound is all there is.
    var hasEdits: Bool {
        guard phase != .example, !trial, ![.saving, .saved].contains(keeping) else { return false }
        // An exported transcript does not replace the sound.
        let sound = recording != nil && hasRecording && !recordingSaved && !audioKept
        return sound || (!meeting.rows.isEmpty && !saved)
    }
    /// Available once the microphone is off.
    var hasRecording: Bool {
        [.finishing, .finished].contains(phase) && ((recording?.samples ?? 0) > 0 || (opened && audioKept))
    }
    var title: String? { started.map { Record.title($0) } }
    var installed: Bool { runtime.installed }

    init(_ runtime: Runtime = Runtime(), book: VoiceBook = VoiceBook(), library: Library? = nil,
         readInputs: @escaping () -> (InputDevice?, [InputDevice]) = { (InputDevice.standard(), InputDevice.all()) }) {
        self.runtime = runtime
        self.readInputs = readInputs
        self.book = book
        self.library = library
        kept = library?.count ?? 0
        phase = runtime.installed ? .idle : .setup
        following = player.$time.combineLatest(player.$playing).sink { [weak self] time, playing in
            guard let self else { return }
            let ms = Int(time * 1000)
            let row = playing ? self.meeting.rows.lastIndex { $0.start <= ms + 60 && ms < $0.end + 250 } : nil
            // Between two remarks the last one stays, so the page does not flicker.
            if row != self.playingRow && (row != nil || !playing) { self.playingRow = row }
        }
    }

    /// The keychain may ask a question, so this waits in the background.
    func loadVoices(_ load: @escaping () -> VoiceBook) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let read = load()
            DispatchQueue.main.async {
                self?.book = read
                self?.updateVoices()
            }
        }
    }

    // MARK: Microphone

    /// The device a meeting would use now. A missing choice falls back to the system input.
    var input: InputDevice? { inputs.first { $0.id == inputID } ?? standardInput }
    private var standardInput: InputDevice?

    func refreshInputs() {
        let (standard, all) = readInputs()
        guard standard != standardInput || all != inputs else { return }
        standardInput = standard
        inputs = all
    }

    var standardInputName: String { standardInput?.name ?? L("없음", "None") }

    /// Something about the microphone that is better changed before the meeting.
    var inputAdvice: String? {
        guard let input else { return L("연결된 마이크가 없습니다.", "No microphone is connected.") }
        if input.volume == 0 { return L("입력 음량이 0입니다. 시스템 설정의 사운드에서 높여 주세요.", "The input volume is 0. Raise it in System Settings, under Sound.") }
        if input.bluetooth { return L("블루투스 마이크는 음질이 낮고 한 사람의 목소리에 맞춰져 있습니다. 내장 또는 USB 마이크를 권합니다.", "Bluetooth microphones have lower quality and favor one person. A built-in or USB microphone is better.") }
        return nil
    }

    var soundAdvice: String? {
        switch sound {
        case .clipped: return L("소리가 너무 커서 찢어집니다. 마이크를 멀리 두거나 입력 음량을 낮추세요.", "The sound is too loud and distorts. Move the mic away or lower the input volume.")
        case .silent: return L("소리가 들어오지 않습니다. 마이크와 입력 음량을 확인하세요.", "No sound is coming in. Check the microphone and input volume.")
        case .quiet: return L("소리가 작습니다. 마이크를 더 가까이 두거나 입력 음량을 높이세요.", "The sound is quiet. Move the mic closer or raise the input volume.")
        case .good: return L("소리 크기가 적당합니다.", "The sound level is good.")
        case .listening: return nil
        }
    }

    /// A Mac that falls asleep on its own would end the recording.
    private func stayAwake(_ on: Bool) {
        if on, awake == nil {
            awake = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Recording a meeting")
        } else if !on, let awake {
            ProcessInfo.processInfo.endActivity(awake)
            self.awake = nil
        }
    }

    func showExample() {
        guard !phase.active else { return }
        phase = .example
        meeting = .sample
        recording = nil
        forgetKeeping()
        clearVoices()
        elapsed = 33200
        through = elapsed
        error = ""
        notice = ""
        saved = false
        trial = false
    }

    func reset() {
        if hasEdits && !confirm(L("새 회의를 준비할까요?", "Start a new meeting?"), L("저장하지 않은 전문과 녹음은 사라집니다.", "The unsaved transcript and recording will be lost."), L("새 회의", "New Meeting")) { return }
        shutdown()
        clearMeeting()
    }

    private func clearMeeting() {
        meeting = Meeting()
        clearVoices()
        forgetKeeping()
        elapsed = 0
        through = 0
        phase = installed ? .idle : .setup
        status = ""
        error = ""
        notice = ""
        saved = false
        recording = nil
        recordingSaved = false
        progress = 0
        copied = false
        trial = false
        micName = ""
        permissionMissing = false
        clock.meter = Clock.silence
    }

    func checkModels() {
        guard phase == .setup, installed else { return }
        error = ""
        verified = false
        status = L("내장 모델을 점검하고 있습니다.", "Checking the built-in models.")
        phase = .checking
        prepareEngine()
        engine?.start(mode: "check")
    }

    func start(trial: Bool = false) {
        guard phase == .idle else { return }
        self.trial = trial
        error = ""
        notice = ""
        permissionMissing = false
        phase = .loading
        status = L("마이크 접근을 확인하고 있습니다.", "Checking microphone access.")
        let id = UUID()
        sessionID = id
        AVCaptureDevice.requestAccess(for: .audio) { [weak self] permitted in
            DispatchQueue.main.async {
                guard let self, self.sessionID == id, self.phase == .loading else { return }
                guard permitted else {
                    self.phase = .idle
                    self.trial = false
                    self.error = L("시스템 설정에서 \(AppName.display)의 마이크 접근을 허용해 주세요.", "Allow \(AppName.display) to use the microphone in System Settings.")
                    self.permissionMissing = true
                    return
                }
                self.status = L("음성 엔진을 시작하고 있습니다.", "Starting the speech engine.")
                self.prepareEngine()
                self.engine?.start(maxSpeakers: self.limit)
            }
        }
    }

    private func prepareEngine() {
        let id = UUID()
        sessionID = id
        engine = Engine(runtime) { [weak self] report in
            guard let self, self.sessionID == id else { return }
            self.receive(report)
        }
    }

    private func startInput() {
        guard phase == .loading, let writer = engine?.writer else { return }
        let id = sessionID
        recording = Recording()
        recordingSaved = false
        progress = 0
        sound = .listening
        lastCheck = SoundCheck()
        let input = Microphone(writer: writer, recording: recording) { [weak self] ms, value, check in
            guard let self, self.sessionID == id, [.live, .finishing].contains(self.phase) else { return }
            self.elapsed = ms
            self.lastCheck = check
            if self.sound != check.live { self.sound = check.live }
            self.clock.meter = Array(self.clock.meter.dropFirst()) + [value]
            if self.trial && ms >= 15000 { self.stop() }
        } onError: { [weak self] message in
            guard let self, self.sessionID == id else { return }
            self.error = message
            self.stop()
        }
        mic = input
        do {
            refreshInputs()
            let chosen = inputs.first { $0.id == inputID && $0 != standardInput }
            try input.start(chosen)
            micName = self.input?.name ?? L("기본 마이크", "Default microphone")
            phase = .live
            started = Date()
            status = ""
        } catch {
            self.error = error.localizedDescription
            shutdown()
            recording = nil
            trial = false
            phase = .idle
        }
    }

    func stop() {
        guard phase == .live else { return }
        phase = .finishing
        status = L("전체 녹음으로 화자와 발언을 다시 맞추고 있습니다.", "Matching speakers and words again using the full recording.")
        mic?.stop()
        mic = nil
        sound = trial ? lastCheck.final : .listening
        // The live text is safe from here on, whatever the final pass does.
        keep(audio: false)
    }

    // MARK: Encrypted library

    private func forgetKeeping() {
        sound = .listening
        player.clear()
        keeping = .none
        keepingAudio = false
        audioKept = false
        lastKept = .distantPast
        opened = false
        started = nil
    }

    /// Store or update this meeting. The sound is added once, when it is complete.
    private func keep(audio: Bool) {
        guard let library, !trial, let started, [.live, .finishing, .finished].contains(phase),
              !meeting.rows.isEmpty || (recording?.samples ?? 0) > 0 || opened else { return }
        let id = meetingID
        var record = Record(id: id, started: started, length: elapsed, meeting: meeting)
        for i in record.meeting.rows.indices { record.meeting.rows[i].pending = false }
        let sound = audio && phase != .live && !audioKept && (recording?.samples ?? 0) > 0 ? recording : nil
        if sound != nil {
            audioKept = true
            keepingAudio = true
        }
        keeping = .saving
        keepRequest += 1
        lastKept = Date()
        let request = keepRequest
        library.queue.async { [weak self] in
            let result = Result {
                try library.save(record)
                if let sound { try library.saveAudio(sound.m4a(), id) }
            }
            let count = library.count
            DispatchQueue.main.async {
                guard let self else { return }
                self.kept = count
                guard self.meetingID == id else { return }
                if sound != nil { self.keepingAudio = false }
                switch result {
                case .success:
                    guard self.keepRequest == request else { return }
                    self.keeping = .saved
                    // An earlier attempt may have failed before the sound was written.
                    if self.phase == .finished && !self.audioKept { self.addMissingSound() }
                case .failure(let problem):
                    if sound != nil { self.audioKept = false }
                    self.keeping = .failed
                    self.error = Self.describe(problem)
                }
            }
        }
    }

    private func addMissingSound() {
        if (recording?.samples ?? 0) > 0 { keep(audio: true) }
    }

    /// After a refused key or a full disk.
    func keepAgain() {
        error = ""
        KeyStore.shared.retry()
        keep(audio: true)
    }

    private static func describe(_ problem: Error) -> String {
        if case Library.Failure.keyRefused = problem {
            return L("키체인의 암호 키를 사용할 수 없습니다. 키체인 접근을 허용한 뒤 다시 시도해 주세요.", "The key in your keychain is not available. Allow keychain access, then try again.")
        }
        return L("회의록 파일을 처리하지 못했습니다. 저장 공간을 확인한 뒤 다시 시도해 주세요.", "Couldn't process the meeting file. Check free space, then try again.")
    }

    func showLibrary() {
        guard let library, [.idle, .library].contains(phase) else { return }
        phase = .library
        error = ""
        KeyStore.shared.retry()
        listing = true
        library.queue.async { [weak self] in
            let result = Result { try library.list() }
            DispatchQueue.main.async {
                guard let self else { return }
                self.listing = false
                switch result {
                case .success(let list):
                    self.entries = list
                    self.kept = list.count
                case .failure(let problem):
                    self.entries = []
                    if self.phase == .library { self.error = Self.describe(problem) }
                }
            }
        }
    }

    func closeLibrary() {
        guard phase == .library else { return }
        entries = []
        error = ""
        phase = installed ? .idle : .setup
    }

    func open(_ entry: Library.Entry) {
        guard phase == .library, let record = entry.record else { return }
        clearMeeting()
        meetingID = record.id
        meeting = record.meeting
        started = record.started
        elapsed = record.length
        through = record.length
        opened = true
        audioKept = entry.hasAudio
        keeping = .saved
        phase = .finished
    }

    /// Back from one kept meeting to the list.
    func closeOpened() {
        guard opened else { return }
        if hasEdits && !confirm(L("변경 내용을 저장하지 않고 닫을까요?", "Close without saving changes?"), L("마지막 수정 내용이 사라집니다.", "Your latest changes will be lost."), L("닫기", "Close")) { return }
        shutdown()
        clearMeeting()
        phase = .library
        showLibrary()
    }

    func delete(_ entry: Library.Entry) {
        guard let library else { return }
        library.queue.async { [weak self] in
            let result = Result { try library.delete(entry.id) }
            DispatchQueue.main.async {
                guard let self else { return }
                self.showLibrary()
                if case .failure = result { self.error = L("회의록을 삭제하지 못했습니다. 다시 시도해 주세요.", "Couldn't delete the meeting. Try again.") }
            }
        }
    }

    /// The current sound, or the kept copy of it.
    private func soundSource() -> (() throws -> Data)? {
        guard hasRecording else { return nil }
        if let recording { return { try recording.m4a() } }
        guard let library else { return nil }
        let id = meetingID
        return { try library.queue.sync { try library.audio(id) } }
    }

    func togglePlayback() { player.playing ? player.pause() : play() }

    func play(from ms: Int? = nil) {
        guard phase == .finished, let source = soundSource() else { return }
        player.play(from: ms.map { Double($0) / 1000 }, load: source) { [weak self] in
            self?.error = L("녹음을 재생하지 못했습니다.", "Couldn't play the recording.")
        }
    }

    /// For tests and pictures, which have no microphone.
    func keep(_ sound: Recording, since: Date? = nil) {
        recording = sound
        started = since
    }

    /// Keep the live transcript instead of waiting for the final pass.
    func finishNow() {
        guard phase == .finishing else { return }
        shutdown()
        for i in meeting.rows.indices { meeting.rows[i].pending = false }
        status = ""
        notice = ""
        phase = .finished
        keep(audio: true)
    }

    func receive(_ report: Report) {
        switch report.event {
        case "status": status = report.message ?? ""
        case "checked":
            verified = true
            phase = .setup
            status = ""
            engine = nil
        case "ready": startInput()
        case "finishing": keep(audio: true)  // The engine has read the last sample.
        case "progress": progress = min(1, Double(report.through ?? 0) / Double(max(1, elapsed)))
        case "warning": notice = report.message ?? ""
        case "transcript", "final":
            if let rows = report.rows {
                meeting.rows = rows
                if let heard = report.voices {
                    voices = heard
                    updateVoices()
                }
                saved = false
                notice = ""
            }
            if let through = report.through { self.through = through }
            // A long meeting should survive a crash or a power cut, at least as text.
            if phase == .live && !meeting.rows.isEmpty && Date().timeIntervalSince(lastKept) > 30 { keep(audio: false) }
            if report.event == "final" {
                elapsed = max(elapsed, through)
                book.flush()
                status = ""
                phase = .finished
                engine = nil
                keep(audio: true)
            }
        case "error":
            error = report.message ?? L("음성 엔진을 확인해 주세요.", "Check the speech engine.")
            let checking = phase == .checking
            verified = false
            status = ""
            shutdown()
            if checking { phase = .setup }
            else if !meeting.rows.isEmpty || (!trial && (recording?.samples ?? 0) > 0) {
                phase = .finished
                keep(audio: true)
            }
            else { phase = .idle }
            if phase == .idle {
                elapsed = 0
                through = 0
                trial = false
                recording = nil
                clock.meter = Clock.silence
            }
        default: break
        }
    }

    func rename(_ speaker: String, to name: String, remember: Bool = true) {
        meeting.rename(speaker, name)
        // Otherwise a cleared name falls back to the automatic one.
        meeting.recognized[speaker] = nil
        decided.insert(speaker)
        if remember && meeting.names[speaker] != nil {
            remembering.insert(speaker)
        } else {
            remembering.remove(speaker)
            book.forget(key: key(speaker))
        }
        updateVoices()
        saved = false
        keep(audio: false)
    }

    func isRecognized(_ speaker: String) -> Bool {
        meeting.names[speaker] == nil && meeting.recognized[speaker] != nil
    }

    func willRemember(_ speaker: String) -> Bool {
        !decided.contains(speaker) || remembering.contains(speaker)
    }

    /// A stored name to offer when the match is too weak to show by itself.
    func suggestion(_ speaker: String) -> String? {
        guard meeting.names[speaker] == nil, meeting.recognized[speaker] == nil, let voice = voices[speaker],
              let best = book.closest(voice, except: Set(meeting.names.values).union(meeting.recognized.values)),
              best.score >= VoiceBook.hint else { return nil }
        return best.name
    }

    /// Too little speech so far to keep this voice.
    func needsMoreSpeech(_ speaker: String) -> Bool {
        (voices[speaker]?.ms ?? 0) < VoiceBook.minimumSpeech
    }

    /// What happened to the voices of the people named in this meeting.
    var voiceNote: String? {
        guard phase != .example, !opened else { return nil }
        let named = meeting.participants.filter { remembering.contains($0) && meeting.names[$0] != nil }
        guard !named.isEmpty else { return nil }
        if !book.enabled {
            return L("목소리 기억이 꺼져 있어 목소리는 저장하지 않았습니다.", "Voice memory is off, so no voices were saved.")
        }
        func list(_ ids: [String]) -> String { ids.compactMap { meeting.names[$0] }.joined(separator: ", ") }
        let missing = named.filter { !book.holds(key: key($0)) }
        if !missing.isEmpty {
            return phase == .live || phase == .finishing
                ? L("\(list(missing)): 3초 이상 말하면 목소리를 저장합니다.", "\(list(missing)): the voice is saved after 3 seconds of speech.")
                : L("\(list(missing)): 말한 시간이 짧아 목소리를 저장하지 못했습니다.", "\(list(missing)): too little speech to save the voice.")
        }
        for id in named {
            if let name = meeting.names[id], let voice = voices[id],
               let other = book.closest(voice, except: [name]), other.score >= VoiceBook.threshold,
               !named.contains(where: { meeting.names[$0] == other.name }) {
                return L("\(name), \(other.name): 목소리가 비슷합니다. 같은 사람이면 설정에서 하나를 삭제하세요.", "\(name) and \(other.name) sound alike. If they are one person, delete one in Settings.")
            }
        }
        return L("목소리 저장됨: \(list(named))", "Voice saved: \(list(named))")
    }

    func setVoiceMemory(_ on: Bool) {
        book.setEnabled(on)
        updateVoices()
    }

    /// Also stop the current meeting from storing the same person again.
    func forgetVoice(_ name: String) {
        remembering = remembering.filter { meeting.names[$0] != name }
        book.remove(name)
        updateVoices()
    }

    func forgetAllVoices() {
        remembering = []
        book.removeAll()
        updateVoices()
    }

    private func key(_ speaker: String) -> String { "\(meetingID.uuidString)/\(speaker)" }

    private func clearVoices() {
        voices = [:]
        decided = []
        remembering = []
        meetingID = UUID()
    }

    private func updateVoices() {
        // A kept meeting has its names but no voices to compare.
        guard !opened else { return }
        for speaker in remembering {
            if let voice = voices[speaker], let name = meeting.names[speaker] {
                book.remember(name, key: key(speaker), voice: voice)
            }
        }
        meeting.recognized = book.recognize(voices.filter { !decided.contains($0.key) },
                                            taken: Set(meeting.names.values), current: meeting.recognized)
    }

    func correct(_ index: Int, to id: String, text: String) {
        guard [.finished, .example].contains(phase), meeting.rows.indices.contains(index) else { return }
        let text = Meeting.singleLine(text)
        guard !text.isEmpty else { return }
        meeting.rows[index].speaker = id
        meeting.rows[index].text = text
        meeting.rows[index].pending = false
        saved = false
        keep(audio: false)
    }

    func copyText() {
        guard !meeting.rows.isEmpty else { return }
        NSPasteboard.general.clearContents()
        copied = NSPasteboard.general.setString(meeting.plainText, forType: .string)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.copied = false }
    }

    private func destination(_ title: String, _ type: UTType) -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [type]
        panel.canCreateDirectories = true
        // A colon is not allowed in a file name.
        let date = Record.title(started ?? Date()).replacingOccurrences(of: ":", with: ".")
        panel.nameFieldStringValue = "\(date) \(title).\(type.preferredFilenameExtension ?? "")"
        panel.message = L("내보낸 파일은 암호화되지 않습니다.", "Exported files are not encrypted.")
        return panel.runModal() == .OK ? panel.url : nil
    }

    func saveRecording() {
        guard hasRecording, !exporting,
              let url = destination(trial ? L("마이크 시험 녹음", "Microphone Test Recording") : L("회의 녹음", "Meeting Recording"),
                                    .mpeg4Audio) else { return }
        exportRecording(to: url)
    }

    func exportRecording(to url: URL) {
        guard let source = soundSource(), !exporting else { return }
        let id = meetingID
        exporting = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result { try source().write(to: url, options: .atomic) }
            DispatchQueue.main.async {
                guard let self else { return }
                self.exporting = false
                guard self.meetingID == id else { return }
                switch result {
                case .success: self.recordingSaved = true
                case .failure: self.error = L("녹음을 저장하지 못했습니다. 저장 공간을 확인하거나 다른 위치를 선택해 주세요.", "Couldn't save the recording. Check free space or choose another location.")
                }
            }
        }
    }

    func save() {
        guard !meeting.rows.isEmpty else { return }
        let title = trial ? L("마이크 시험", "Microphone Test") : phase == .example ? L("예시 전문", "Example Transcript") : (phase == .finished ? L("회의 전문", "Meeting Transcript") : L("실시간 기록", "Live Transcript"))
        guard let url = destination(title, .plainText) else { return }
        do {
            try meeting.plainText.write(to: url, atomically: true, encoding: .utf8)
            saved = true
        } catch {
            self.error = L("파일을 저장하지 못했습니다. 다른 위치를 선택해 주세요.", "Couldn't save the file. Choose another location.")
        }
    }

    func mayQuit() -> Bool {
        if exporting || keepingAudio {
            guard confirm(L("녹음을 저장하고 있습니다. 종료할까요?", "The recording is being saved. Quit anyway?"),
                           L("지금 종료하면 녹음 파일이 만들어지지 않습니다.", "If you quit now, the recording file will not be created."), L("종료", "Quit"))
            else { return false }
        }
        if phase.active {
            return confirm(L("\(AppName.display)을 종료할까요?", "Quit \(AppName.display)?"), phase == .checking ? L("진행 중인 모델 점검이 중단됩니다.", "The model check in progress will stop.") :
                           L("현재 처리가 중단되고 저장하지 않은 기록은 사라집니다.", "Processing will stop and anything unsaved will be lost."), L("종료", "Quit"))
        }
        return !hasEdits || confirm(L("저장하지 않고 종료할까요?", "Quit without saving?"), L("이 회의의 전문과 녹음이 사라집니다.", "This meeting's transcript and recording will be lost."), L("종료", "Quit"))
    }

    private func confirm(_ title: String, _ description: String, _ action: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = description
        alert.addButton(withTitle: L("취소", "Cancel"))
        alert.addButton(withTitle: action)
        return alert.runModal() == .alertSecondButtonReturn
    }

    func shutdown() {
        book.flush()
        player.clear()
        sessionID = UUID()
        mic?.stop()
        mic = nil
        engine?.cancel()
        engine = nil
    }

    /// Let a small text update reach the disk before the app goes away.
    func finishKeeping() {
        guard let library, keeping == .saving else { return }
        let done = DispatchSemaphore(value: 0)
        library.queue.async { done.signal() }
        _ = done.wait(timeout: .now() + 3)
    }
}
