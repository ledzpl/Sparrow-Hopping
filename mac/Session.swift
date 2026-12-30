import AppKit
import AVFoundation
import Combine
import CryptoKit
import SwiftUI
import UniformTypeIdentifiers

enum Phase {
    case setup, checking, idle, loading, live, finishing, finished, library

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
    /// The engine writes the text. It needs a while to load and can fail, and recording
    /// goes on without it.
    enum LiveText { case preparing, running, stopped }
    @Published var liveText = LiveText.running
    @Published var status = ""
    @Published var error = ""
    @Published var notice = ""
    @Published var limit = 0
    @Published var language = SpeechLanguage.saved() {
        didSet { UserDefaults.standard.set(language, forKey: SpeechLanguage.key) }
    }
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
    /// Another microphone stands in for the one of this meeting. Stays until that one is back.
    @Published private(set) var standIn = ""
    /// Speech hardly rises above the background.
    @Published private(set) var noisy = false
    private var noiseChecked = 0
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
    /// The engine may fail while recording goes on. A new one hears it all again.
    private var failures = 0
    private var lastFailure = -Double.infinity
    static var forgiveAfter = 600.0
    private var triedFinalAgain = false
    private var lastReport = 0.0
    private var catchingUp = false
    /// Speaker numbers of a restarted engine, by the numbers already on screen.
    private var aliases: [String: String]?
    private var savedParts = 0
    @Published private(set) var lowSpace = false
    /// Pieces of this meeting that could not be written yet. The recording still has them.
    @Published private(set) var missingParts = Set<Int>()
    @Published var recovered = ""
    static var restartDelay = 2.0
    static var loadingLimit = 180.0
    /// Recording ended without being asked to. Someone has to notice.
    var alarm = {
        NSSound.beep()
        NSApp?.requestUserAttention(.criticalRequest)
    }
    private var mic: Microphone?
    private var sessionID = UUID()
    /// Something would be lost for good. Without any text, the sound is all there is.
    var hasEdits: Bool {
        guard ![.saving, .saved].contains(keeping) else { return false }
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
        guard let input else {
            return L("마이크를 연결하거나 시스템 설정의 사운드에서 입력 장치를 확인해 주세요.",
                     "Connect a microphone or check your input device in System Settings under Sound.")
        }
        if input.volume == 0 { return L("입력 음량이 0입니다. 시스템 설정의 사운드에서 높여 주세요.", "The input volume is 0. Raise it in System Settings, under Sound.") }
        if input.bluetooth { return L("블루투스 마이크는 음질이 낮고 한 사람의 목소리에 맞춰져 있습니다. 내장 또는 USB 마이크를 권합니다.", "Bluetooth microphones have lower quality and favor one person. A built-in or USB microphone is better.") }
        return nil
    }

    var soundAdvice: String? {
        switch sound {
        case .clipped: return L("소리가 너무 커서 찢어집니다. 마이크를 멀리 두거나 입력 음량을 낮추세요.", "The sound is too loud and distorts. Move the mic away or lower the input volume.")
        case .silent: return L("소리가 들어오지 않습니다. 마이크와 입력 음량을 확인하세요.", "No sound is coming in. Check the microphone and input volume.")
        case .listening:
            return noisy ? L("주변 소음에 비해 말소리가 작습니다. 마이크를 말하는 사람 가까이 옮기거나 소음을 줄여 주세요.", "Speech is hard to hear over the background noise. Move the mic closer to the speakers or reduce the noise.") : nil
        }
    }

    func judgeNoise(_ contrast: @autoclosure () -> Float?, at ms: Int) {
        guard ms - noiseChecked >= 5000 else { return }
        noiseChecked = ms
        let spoken = meeting.rows.reversed().prefix { $0.end > ms - 60_000 }.reduce(0) { $0 + $1.end - max($1.start, ms - 60_000) }
        let now = SoundCheck.noisy(contrast(), spoken: spoken, already: noisy)
        if now != noisy { noisy = now }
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
        failures = 0
        triedFinalAgain = false
        liveText = .running
        catchingUp = false
        aliases = nil
        savedParts = 0
        lowSpace = false
        missingParts = []
        recordingSaved = false
        progress = 0
        copied = false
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

    func start() {
        guard phase == .idle else { return }
        error = ""
        notice = ""
        permissionMissing = false
        guard Self.freeSpace > 1_000_000_000 else {
            error = L("저장 공간이 1 GB보다 적어 녹음할 수 없습니다. 공간을 확보한 뒤 다시 시도해 주세요.", "There is less than 1 GB of free space. Free up some space, then try again.")
            return
        }
        phase = .loading
        status = L("마이크 접근을 확인하고 있습니다.", "Checking microphone access.")
        let id = UUID()
        sessionID = id
        AVCaptureDevice.requestAccess(for: .audio) { [weak self] permitted in
            DispatchQueue.main.async {
                guard let self, self.sessionID == id, self.phase == .loading else { return }
                guard permitted else {
                    self.phase = .idle
                    self.error = L("시스템 설정에서 \(AppName.display)의 마이크 접근을 허용해 주세요.", "Allow \(AppName.display) to use the microphone in System Settings.")
                    self.permissionMissing = true
                    return
                }
                self.startInput()
            }
        }
    }

    static var freeSpace: Int64 {
        let folder = FileManager.default.temporaryDirectory
        return (try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? .max
    }

    private func prepareEngine() {
        let id = UUID()
        sessionID = id
        lastReport = ProcessInfo.processInfo.systemUptime
        liveText = .preparing
        // A model that never finishes loading must not keep the text waiting.
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.loadingLimit) { [weak self] in
            guard let self, self.sessionID == id, self.liveText == .preparing, [.live, .finishing].contains(self.phase) else { return }
            Diagnostics.shared.note("engine not ready after \(Int(Self.loadingLimit)) s")
            self.engineFailed(Report(event: "crashed", message: L("음성 엔진이 응답하지 않습니다. 다른 앱을 닫고 다시 시도해 주세요.", "The speech engine is not responding. Close other apps, then try again.")))
        }
        engine = Engine(runtime) { [weak self] report in
            guard let self, self.sessionID == id else { return }
            self.receive(report)
        }
    }

    /// The microphone comes first. Loading the models can take many seconds, and what
    /// people say in that time belongs to the meeting.
    private func startInput() {
        guard phase == .loading else { return }
        guard let recording = Recording() else {
            shutdown()
            phase = .idle
            error = L("임시 녹음 파일을 만들지 못했습니다. 저장 공간을 확인해 주세요.", "Couldn't create the temporary recording. Check free space.")
            return
        }
        // The meeting, not the engine, decides whether the microphone is current.
        let id = meetingID
        self.recording = recording
        recordingSaved = false
        progress = 0
        sound = .listening
        let input = Microphone(recording: recording) { [weak self] ms, value, check in
            guard let self, self.meetingID == id, [.live, .finishing].contains(self.phase) else { return }
            self.elapsed = ms
            if self.sound != check.live { self.sound = check.live }
            self.judgeNoise(check.contrast, at: ms)
            self.clock.meter = Array(self.clock.meter.dropFirst()) + [value]
            self.keepParts()
            self.watchEngine()
        } onChange: { [weak self] device, away in
            guard let self, self.meetingID == id, self.phase == .live else { return }
            self.refreshInputs()
            self.microphoneChanged(to: device?.name, away: away)
        } onError: { [weak self] message in
            guard let self, self.meetingID == id, self.phase == .live else { return }
            self.error = message
            self.alarm()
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
            startEngine()
        } catch {
            self.error = error.localizedDescription
            shutdown()
            self.recording = nil
            phase = .idle
        }
    }

    /// New live text clears a notice within seconds. A worse microphone for the
    /// rest of the meeting has to stay in sight.
    func microphoneChanged(to name: String?, away: Bool) {
        micName = name ?? micName
        if away {
            standIn = L("마이크 연결이 끊겨 \(micName)(으)로 녹음하고 있습니다. 원래 마이크를 다시 연결하면 돌아갑니다.", "Microphone disconnected. \(micName) is recording until you reconnect it.")
        } else {
            standIn = ""
            notice = L("마이크 연결이 잠시 끊겼습니다. \(micName)(으)로 녹음을 이어갑니다.", "The microphone was interrupted for a moment. Recording goes on with \(micName).")
        }
    }

    func stop() {
        guard phase == .live else { return }
        phase = .finishing
        standIn = ""
        notice = ""
        status = L("전체 녹음으로 화자와 발언을 다시 맞추고 있습니다.", "Matching speakers and words again using the full recording.")
        sound = .listening
        noisy = false
        // The live text is safe from here on, whatever the final pass does.
        keep(audio: false)
        let id = meetingID
        let complete = { [weak self] in
            // The sound is safe too, before the long final pass. Making one file of a
            // long meeting takes a while, so its last seconds go to disk before that.
            guard let self, self.meetingID == id, self.phase != .live else { return }
            self.keepParts(ending: true)
            self.keep(audio: true)
        }
        if let mic { mic.stop(complete) } else {
            recording?.finish()
            complete()
        }
        mic = nil
        lastReport = ProcessInfo.processInfo.systemUptime
        // Without live text there is still the whole recording to work with.
        if engine == nil, recording != nil, installed { restartEngine() }
    }

    // MARK: Encrypted library

    private func forgetKeeping() {
        standIn = ""
        sound = .listening
        noisy = false
        noiseChecked = 0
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
        guard let library, let started, [.live, .finishing, .finished].contains(phase),
              !meeting.rows.isEmpty || (recording?.samples ?? 0) > 0 || opened else { return }
        let id = meetingID
        var record = Record(id: id, started: started, length: elapsed, meeting: meeting)
        // After a crash nothing would complete it, so the copy on disk always is.
        if phase != .finished { record.meeting.complete() }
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
            if case .failure(let problem) = result { Diagnostics.shared.note("meeting not kept: \(Diagnostics.reason(problem))") }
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
                    if case Library.Failure.keyMissing = problem {
                        self.error += " " + L("백업이 없다면 열 수 없는 회의록과 저장된 목소리를 모두 삭제해야 새 회의를 저장할 수 있습니다.", "Without a backup, new meetings can be saved only after you delete every meeting that can't be opened and all saved voices.")
                    }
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
        if case Library.Failure.keyMissing = problem {
            return L("회의록의 암호 키가 키체인에 없습니다. 설정에서 백업한 키를 복원해 주세요.", "The key for your meetings is not in the keychain. Restore your key backup in Settings.")
        }
        if case Library.Failure.keyRefused = problem {
            return L("키체인의 암호 키를 사용할 수 없습니다. 키체인 접근을 허용한 뒤 다시 시도해 주세요.", "The key in your keychain is not available. Allow keychain access, then try again.")
        }
        return L("회의록 파일을 처리하지 못했습니다. 저장 공간을 확인한 뒤 다시 시도해 주세요.", "Couldn't process the meeting file. Check free space, then try again.")
    }

    func showLibrary() {
        guard let library, [.idle, .library].contains(phase) else { return }
        phase = .library
        recovered = ""
        error = ""
        KeyStore.shared.retry()
        listing = true
        library.queue.async { [weak self] in
            // Also what could not be recovered at launch, such as without the key.
            let recovery = Self.recover(library)
            let result = Result { try library.list() }
            DispatchQueue.main.async {
                guard let self else { return }
                self.listing = false
                switch result {
                case .success(let list):
                    self.entries = list
                    self.kept = list.count
                    switch recovery {
                    case .success(let count): if count > 0 { self.recovered = Self.recovered(count) }
                    case .failure(let problem):
                        if self.phase == .library && self.error.isEmpty { self.error = Self.unrecovered(problem) }
                    }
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
        meeting.complete()
        status = ""
        notice = ""
        phase = .finished
        keep(audio: true)
    }

    func receive(_ report: Report) {
        lastReport = ProcessInfo.processInfo.systemUptime
        switch report.event {
        case "status": if phase == .checking { status = report.message ?? "" }  // A meeting has its own words.
        case "checked":
            verified = true
            phase = .setup
            status = ""
            engine = nil
        case "ready":
            liveText = .running
            // All of it, from the first word.
            if let recording, [.live, .finishing].contains(phase) { engine?.feed(recording) }
        case "finishing": keep(audio: true)  // The engine has read the last sample.
        case "progress": progress = min(1, Double(report.through ?? 0) / Double(max(1, elapsed)))
        case "warning": notice = report.message ?? ""
        case "transcript", "final":
            if let rows = report.rows {
                if catchingUp {
                    // Until it has caught up, the text on screen reaches further.
                    if report.event == "transcript" && (report.through ?? 0) < through { return }
                    aliases = Self.matchSpeakers(rows, to: meeting.rows)
                    catchingUp = false
                }
                meeting.rows = rows.map { row in
                    var row = row
                    row.speaker = shown(row.speaker)
                    return row
                }
                if let heard = report.voices {
                    voices = Dictionary(uniqueKeysWithValues: heard.map { (shown($0.key), $0.value) })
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
                meeting.complete()
                book.flush()
                status = ""
                phase = .finished
                engine = nil
                keep(audio: true)
            }
        case "error", "crashed": engineFailed(report)
        default: break
        }
    }

    // MARK: An engine that fails

    private func engineFailed(_ report: Report) {
        let message = report.message ?? L("음성 엔진을 확인해 주세요.", "Check the speech engine.")
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastFailure > Self.forgiveAfter { failures = 0 }
        let crashed = report.event == "crashed", loading = liveText == .preparing
        // Recording goes on whatever happens to the engine.
        if phase == .live, recording != nil {
            retireEngine()
            failures += 1
            lastFailure = now
            catchingUp = !meeting.rows.isEmpty
            guard failures <= 3 else {
                liveText = .stopped
                // An engine that does not even load says what is missing, such as memory.
                notice = (loading ? message : L("실시간 표시를 멈췄습니다.", "Live text has stopped."))
                    + " " + L("녹음은 계속되며 회의가 끝나면 전체를 분석합니다.", "Recording continues, and everything is analyzed after the meeting.")
                return
            }
            liveText = .preparing
            notice = L("음성 엔진을 다시 시작하고 있습니다. 녹음은 계속됩니다.", "Restarting the speech engine. Recording continues.")
            let id = meetingID
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.restartDelay * Double(failures)) { [weak self] in
                guard let self, self.meetingID == id, self.phase == .live, self.engine == nil else { return }
                self.restartEngine()
            }
            return
        }
        // One more try for the final text. An error in the analysis itself would only repeat.
        if phase == .finishing, crashed || loading, recording != nil, installed, !triedFinalAgain {
            retireEngine()
            triedFinalAgain = true
            restartEngine()
            return
        }
        let checking = phase == .checking
        error = message
        verified = false
        status = ""
        shutdown()
        if checking { phase = .setup }
        else if !meeting.rows.isEmpty || (recording?.samples ?? 0) > 0 {
            meeting.complete()
            phase = .finished
            keep(audio: true)
        } else {
            phase = .idle
            elapsed = 0
            through = 0
            recording = nil
            clock.meter = Clock.silence
        }
    }

    private func retireEngine() {
        sessionID = UUID()
        engine?.cancel()
        engine = nil
    }

    private func restartEngine() {
        Diagnostics.shared.note("engine restart \(failures)")
        catchingUp = !meeting.rows.isEmpty
        aliases = nil
        progress = 0
        startEngine()
    }

    /// Tests call this directly, since they have no microphone.
    func startEngine() {
        prepareEngine()
        engine?.start(maxSpeakers: limit, language: language)
    }

    /// An engine can also hang without ending. It normally reports every 3 seconds.
    private func watchEngine() {
        guard phase == .live, engine != nil, liveText == .running, elapsed - through > 90_000,
              ProcessInfo.processInfo.systemUptime - lastReport > 90 else { return }
        Diagnostics.shared.note("engine silent for 90 s")
        engineFailed(Report(event: "crashed"))
    }

    /// The same people by when they spoke, since a new engine counts from s1 again.
    static func matchSpeakers(_ fresh: [Speech], to shown: [Speech]) -> [String: String] {
        var shared: [String: [String: Int]] = [:]
        var first = 0
        for row in fresh where row.speaker != "unknown" {
            while first < shown.count && shown[first].end + 60_000 < row.start { first += 1 }
            for old in shown[first...] {
                if old.start >= row.end + 60_000 { break }
                let time = min(row.end, old.end) - max(row.start, old.start)
                if old.speaker != "unknown" && time > 0 { shared[row.speaker, default: [:]][old.speaker, default: 0] += time }
            }
        }
        var result: [String: String] = [:], taken = Set<String>()
        let pairs = shared.flatMap { new in new.value.map { (new.key, $0.key, $0.value) } }
        for (new, old, _) in pairs.sorted(by: { ($0.2, $1.0, $1.1) > ($1.2, $0.0, $0.1) }) where result[new] == nil && !taken.contains(old) {
            result[new] = old
            taken.insert(old)
        }
        return result
    }

    private func shown(_ speaker: String) -> String {
        guard speaker != "unknown", let known = aliases else { return speaker }
        if let id = known[speaker] { return id }
        // Never reuse the number of someone who has already been shown or named.
        let used = Set(known.values).union(meeting.participants).union(meeting.names.keys)
        let id = used.contains(speaker) ? "s\((used.compactMap { Int($0.dropFirst()) }.max() ?? 0) + 1)" : speaker
        aliases?[speaker] = id
        return id
    }

    // MARK: Safe while recording

    /// Every 30 seconds of sound is encrypted at once, so a crash or a power cut
    /// costs at most the last piece. With the microphone off, `ending` makes a
    /// shorter piece of what is left.
    func keepParts(ending: Bool = false) {
        guard let library, let recording, phase == .live || ending && !audioKept else { return }
        let size = Library.partLength, samples = recording.samples
        let id = meetingID, first = savedParts
        while samples >= (savedParts + 1) * size { savedParts += 1 }
        if ending && samples > savedParts * size { savedParts += 1 }
        guard savedParts > first else { return }
        lowSpace = Self.freeSpace < 1_000_000_000
        if first == 0 && keeping == .none { keep(audio: false) }
        // With each new piece, also try again what failed before.
        for index in missingParts.sorted() + Array(first..<savedParts) {
            let again = missingParts.contains(index)
            library.queue.async { [weak self] in
                var kept = false
                do {
                    guard let raw = recording.raw(at: index * size, count: min(size, samples - index * size)) else { throw CocoaError(.fileReadCorruptFile) }
                    try library.savePart(raw, id, index)
                    kept = true
                } catch {
                    // Once for each piece, or two hours of this would push the start out of the log.
                    if !again { Diagnostics.shared.note("piece \(index) not kept: \(Diagnostics.reason(error))") }
                }
                DispatchQueue.main.async {
                    guard let self, self.meetingID == id, self.missingParts.contains(index) == kept else { return }
                    if kept { self.missingParts.remove(index) } else { self.missingParts.insert(index) }
                }
            }
        }
    }

    /// Runs once at launch: files of the earlier version, then unfinished meetings.
    func prepareLibrary(from old: URL?, to new: URL) {
        guard let library else { return }
        var message = "", problem = ""
        library.queue.sync {
            if let old {
                do {
                    let copied = try Migration.copy(from: old, to: new)
                    if copied > 0 { Diagnostics.shared.note("copied \(copied) files of 0.9") }
                    Migration.keepKorean(copied: copied)
                } catch {
                    Diagnostics.shared.note("copying 0.9 failed: \(Diagnostics.reason(error))")
                    problem = L("이전 버전의 회의록을 모두 가져오지 못했습니다. 저장 공간을 확인하고 앱을 다시 열어 주세요. 원본은 그대로 있습니다.", "Couldn't copy all meetings of the earlier version. Check free space and open the app again. The originals are unchanged.")
                }
            }
            switch Self.recover(library) {
            case .success(let count): if count > 0 { message = Self.recovered(count) }
            case .failure(let failure): problem += (problem.isEmpty ? "" : " ") + Self.unrecovered(failure)
            }
        }
        let count = library.count
        DispatchQueue.main.async {
            self.language = SpeechLanguage.saved()
            self.kept = count
            if self.phase == .idle {
                if !problem.isEmpty { self.error = problem }
                self.recovered = message
            }
        }
    }

    /// On the library's queue.
    private static func recover(_ library: Library) -> Result<Int, Error> {
        let result = Result { try library.recover() }
        switch result {
        case .success(let count): if count > 0 { Diagnostics.shared.note("recovered \(count) meetings") }
        case .failure(let problem): Diagnostics.shared.note("recovery failed: \(Diagnostics.reason(problem))")
        }
        return result
    }

    private static func recovered(_ count: Int) -> String {
        L("갑자기 끝난 회의 \(count)개의 녹음을 복구했습니다. 회의록에서 확인하세요.", "Recovered the recording of \(count) meetings that ended unexpectedly. See Meetings.")
    }

    /// Without this, a meeting that still has its sound would look like text only.
    private static func unrecovered(_ problem: Error) -> String {
        L("갑자기 끝난 회의의 녹음을 아직 복구하지 못했습니다.", "The recording of a meeting that ended unexpectedly couldn't be recovered yet.")
            + " " + describe(problem) + " "
            + L("녹음은 그대로 있으며 회의록을 열면 다시 시도합니다.", "The recording is still there. Opening Meetings tries again.")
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
        guard !opened else { return nil }
        let named = meeting.participants.filter { remembering.contains($0) && meeting.names[$0] != nil }
        guard !named.isEmpty else { return nil }
        guard book.enabled else { return nil }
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
        guard phase == .finished, meeting.rows.indices.contains(index) else { return }
        let text = Meeting.singleLine(text)
        guard !text.isEmpty else { return }
        meeting.rows[index].speaker = id
        meeting.rows[index].text = text
        meeting.rows[index].pending = false
        if meeting.numbers != nil { meeting.complete() }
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
              let url = destination(L("회의 녹음", "Meeting Recording"), .mpeg4Audio) else { return }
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
        let title = phase == .finished ? L("회의 전문", "Meeting Transcript") : L("실시간 기록", "Live Transcript")
        guard let url = destination(title, .plainText) else { return }
        do {
            try meeting.plainText.write(to: url, atomically: true, encoding: .utf8)
            saved = true
        } catch {
            self.error = L("파일을 저장하지 못했습니다. 다른 위치를 선택해 주세요.", "Couldn't save the file. Choose another location.")
        }
    }

    // MARK: Everything at once, and the key

    func exportAll() {
        guard library != nil, !exporting else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = L("여기로 내보내기", "Export Here")
        panel.message = L("모든 전문과 녹음을 이 폴더에 저장합니다. 내보낸 파일은 암호화되지 않습니다.", "Saves every transcript and recording in this folder. Exported files are not encrypted.")
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        exportAll(to: folder)
    }

    func exportAll(to folder: URL) {
        guard let library, !exporting else { return }
        exporting = true
        error = ""
        library.queue.async { [weak self] in
            var failed = 0
            do {
                for entry in try library.list() {
                    guard let record = entry.record else { failed += 1; continue }
                    // Two meetings can start in the same minute.
                    let base = record.title.replacingOccurrences(of: ":", with: ".")
                    var name = base, n = 2
                    while ["txt", "m4a"].contains(where: { FileManager.default.fileExists(atPath: folder.appendingPathComponent("\(name).\($0)").path) }) {
                        name = "\(base) (\(n))"
                        n += 1
                    }
                    do {
                        try Data(record.meeting.plainText.utf8).write(to: folder.appendingPathComponent(name + ".txt"))
                        if entry.hasAudio { try library.audio(entry.id).write(to: folder.appendingPathComponent(name + ".m4a")) }
                    } catch { failed += 1 }
                }
            } catch { failed = max(1, failed) }
            DispatchQueue.main.async {
                guard let self else { return }
                self.exporting = false
                if failed > 0 { self.error = L("회의록 \(failed)개를 내보내지 못했습니다. 저장 공간과 폴더를 확인해 주세요.", "Couldn't export \(failed) meetings. Check free space and the folder.") }
            }
        }
    }

    enum KeyResult: Equatable { case done, password, format, wrongKey, inUse, failed }

    func backUpKey(password: String, to url: URL, _ done: @escaping (KeyResult) -> Void) {
        library?.queue.async {
            var result = KeyResult.failed
            if let key = try? KeyStore.shared.key(create: true), let data = try? KeyBackup.seal(key, password: password),
               (try? data.write(to: url)) != nil { result = .done }
            DispatchQueue.main.async { done(result) }
        }
    }

    /// Never replaces a key that still opens something.
    static func mayRestore(_ new: SymmetricKey, over current: SymmetricKey?, in library: Library) -> KeyResult {
        if let current {
            if current.withUnsafeBytes({ Data($0) }) == new.withUnsafeBytes({ Data($0) }) { return .done }
            if library.opens(with: current) { return .inUse }
        }
        return library.count == 0 || library.opens(with: new) ? .done : .wrongKey
    }

    func restoreKey(_ data: Data, password: String, _ done: @escaping (KeyResult) -> Void) {
        guard let library else { return }
        library.queue.async { [weak self] in
            var result = KeyResult.failed
            do {
                let key = try KeyBackup.open(data, password: password)
                KeyStore.shared.retry()
                result = Self.mayRestore(key, over: try KeyStore.shared.key(create: false), in: library)
                if result == .done { try KeyStore.shared.restore(key) }
            } catch KeyBackup.Failure.password { result = .password
            } catch KeyBackup.Failure.format { result = .format
            } catch { result = .failed }
            DispatchQueue.main.async {
                if result == .done { self?.loadVoices { VoiceBook(file: VoiceBook.standardFile, key: KeyStore.shared.key) } }
                done(result)
            }
        }
    }

    func saveDiagnostics() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "Sparrow Hopping diagnostics.txt"
        panel.message = L("오류 코드와 앱 상태만 들어 있습니다. 이름, 발언, 소리는 없습니다.", "Contains only error codes and app states. No names, words or sound.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try Diagnostics.shared.contents.write(to: url) } catch {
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
                           L("녹음과 분석이 중단됩니다. 저장된 부분까지는 다음에 열 때 복구합니다.", "Recording and analysis will stop. What has been saved so far is recovered the next time you open the app."), L("종료", "Quit"))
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

    /// Let the last changes reach the disk before the app goes away. In the middle of
    /// a meeting, that includes the sound since the last piece.
    func finishKeeping() {
        guard let library else { return }
        let live = phase == .live
        if live {
            mic?.stopAndWait()
            mic = nil
            keep(audio: false)
            keepParts(ending: true)
        }
        guard live || keeping == .saving else { return }
        let done = DispatchSemaphore(value: 0)
        library.queue.async { done.signal() }
        _ = done.wait(timeout: .now() + 3)
    }
}
