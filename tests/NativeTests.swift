import Foundation
import AVFoundation
import CryptoKit

@main
enum NativeTests {
    /// The export must play back as the same sound, and never touch a good file on failure.
    static func recording() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let kept = Recording()!
        precondition(kept.samples == 0)
        // Seven seconds that rise in pitch, in uneven pieces with one bad value.
        var wave = (0..<112_000).map { (i: Int) -> Float in
            let time = Double(i) / 16000, pitch = 200 + Double(i) / 400
            return Float(0.3 * sin(2 * Double.pi * pitch * time))
        }
        wave[50] = .nan
        wave[51] = 9
        for start in stride(from: 0, to: wave.count, by: 1371) {
            kept.append(Array(wave[start..<min(start + 1371, wave.count)]).withUnsafeBytes { Data($0) })
        }
        precondition(kept.milliseconds == 7000 && !kept.incomplete)
        let target = folder.appendingPathComponent("녹음.m4a")
        try Data("old".utf8).write(to: target)
        try kept.export(to: target)
        let file = try AVAudioFile(forReading: target)
        precondition(file.fileFormat.streamDescription.pointee.mFormatID == kAudioFormatMPEG4AAC)
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: buffer)
        precondition(abs(Int(buffer.frameLength) - wave.count) < 4096)
        // Compare the middle, allowing for a small encoder delay.
        let sound = buffer.floatChannelData![0]
        let best = (-2200...2200).map { shift -> Double in
            var ab = 0.0, aa = 0.0, bb = 0.0
            for i in stride(from: 40_000, to: 60_000, by: 3) {
                let a = Double(wave[i]), b = Double(sound[i + shift])
                ab += a * b; aa += a * a; bb += b * b
            }
            return ab / (aa * bb).squareRoot()
        }.max()!
        precondition(best > 0.98, "Export differs from the recording: \(best)")
        precondition(try! FileManager.default.contentsOfDirectory(atPath: folder.path).count == 1)
        let before = try Data(contentsOf: target)
        do {
            try kept.export(to: folder.appendingPathComponent("missing/x.m4a"))
            preconditionFailure("A missing folder must fail")
        } catch {}
        precondition(try! Data(contentsOf: target) == before)
        print("Recording kept without a file name and exported as M4A, match \(best)")
    }

    static func soundCheck() {
        func judge(_ level: Float, seconds: Int = 6) -> SoundCheck {
            var check = SoundCheck()
            for _ in 0..<(seconds * 10) {
                let part = (0..<1600).map { max(-1, min(1, level * sin(Float($0) * 0.2))) }
                part.withUnsafeBufferPointer { check.add($0, clipped: level > 1) }
            }
            return check
        }
        precondition(judge(0.2).live == .listening)
        precondition(judge(0.004).live == .listening)
        precondition(judge(3).live == .clipped)
        precondition(judge(0).live == .silent && judge(0, seconds: 3).live == .listening)
        // Old clipping is forgiven after ten seconds.
        var check = judge(3)
        let calm = (0..<1600).map { 0.1 * sin(Float($0) * 0.2) }
        for _ in 0..<101 { calm.withUnsafeBufferPointer { check.add($0, clipped: false) } }
        precondition(check.live == .listening)
        // Speech that rises 20 dB above the background, and speech that hardly does.
        func minute(_ quiet: Float, seconds: Int = 60) -> Float? {
            var check = SoundCheck()
            for i in 0..<(seconds * 10) {
                let level: Float = i % 10 < 5 ? 0.02 : quiet
                let part = (0..<1600).map { level * sin(Float($0) * 0.2) }
                part.withUnsafeBufferPointer { check.add($0, clipped: false) }
            }
            return check.contrast
        }
        precondition(abs(minute(0.002)! - 20) < 0.1 && minute(0.002, seconds: 59) == nil)
        precondition(!SoundCheck.noisy(minute(0.002), spoken: 30_000, already: false))
        precondition(SoundCheck.noisy(minute(0.01), spoken: 30_000, already: false))
        precondition(!SoundCheck.noisy(minute(0.01), spoken: 5_000, already: false) && !SoundCheck.noisy(nil, spoken: 30_000, already: true))
        precondition(!SoundCheck.noisy(8.5, spoken: 30_000, already: false) && SoundCheck.noisy(8.5, spoken: 30_000, already: true))
        // Quiet meetings become louder, never silence, never softer, never past full scale.
        precondition(Recording.gain([]) == 1 && Recording.gain([0, 0, 0]) == 1 && Recording.gain(Array(repeating: 0.3, count: 100)) == 1)
        precondition(abs(Recording.gain(Array(repeating: 0.001, count: 950) + Array(repeating: 0.0126, count: 50)) - 10) < 0.01)
        precondition(Recording.gain(Array(repeating: 0.001, count: 100)) == 16)
        precondition(Recording.louder(1000, 10) == 10000 && Recording.louder(.min, 16) >= -32767 && Recording.louder(.max, 16) <= 32767)
        precondition(stride(from: 0, to: 32000, by: 100).map { Recording.louder(Int16($0), 4) }.reduce((true, Int16(-1))) { ($0.0 && $1 >= $0.1, $1) }.0)
        let all = InputDevice.all()
        precondition(InputDevice.standard().map { input in all.contains { $0.id == input.id } } ?? true)
        print("Sound check OK, input devices \(all.count)")
    }

    /// Without real devices: what is opened when a microphone disappears and returns.
    static func microphoneChoice() {
        // Chosen in the app. The cable gets two seconds, then the system input stands in.
        var usb = InputChoice(wanted: "usb")
        usb.opened("usb", present: ["usb", "mac"])
        precondition(!usb.away && usb.step(1, present: ["usb", "mac"], standard: "mac") == .device("usb"))
        precondition((1...4).allSatisfy { usb.step($0, present: ["mac"], standard: "mac") == .wait })
        precondition(usb.step(5, present: ["mac"], standard: "mac") == .system)
        usb.opened("mac", present: ["mac"])
        precondition(usb.away && !usb.returns(present: ["mac"]) && usb.returns(present: ["usb", "mac"]))
        // It is back but does not start. The other one goes on, and it is not tried every second.
        precondition(usb.step(1, present: ["usb", "mac"], standard: "mac") == .device("usb"))
        precondition(usb.step(5, present: ["usb", "mac"], standard: "mac") == .system)
        usb.opened("mac", present: ["usb", "mac"])
        precondition(usb.away && !usb.returns(present: ["usb", "mac"]))
        // The one that stands in fails too. Nothing is gained by waiting.
        precondition(usb.step(1, present: ["other"], standard: "other") == .system)
        // Unplugged and connected again.
        precondition(!usb.returns(present: ["mac"]) && usb.returns(present: ["usb", "mac"]))
        usb.opened("usb", present: ["usb", "mac"])
        precondition(!usb.away && !usb.returns(present: ["usb", "mac"]))

        // Following System Settings. Another input picked there is a choice.
        var system = InputChoice(wanted: nil)
        system.opened("usb", present: ["usb", "mac"])
        precondition(system.step(1, present: ["usb", "mac"], standard: "mac") == .system)
        system.opened("mac", present: ["usb", "mac"])
        precondition(!system.away && system.home == "mac")
        // One that disappeared is not. It comes back whether or not macOS selects it again.
        system.opened("usb", present: ["usb"])
        precondition(system.away && system.returns(present: ["usb", "mac"]))
        precondition(system.step(1, present: ["usb", "mac"], standard: "usb") == .device("mac"))
        precondition(system.step(1, present: ["usb", "mac"], standard: "mac") == .system)
        system.opened("mac", present: ["usb", "mac"])
        precondition(!system.away)
        print("Microphone that disappears, stands in and returns OK")
    }

    /// Interfaces and microphone arrays often do not say where their channels are.
    static func manyChannels() throws {
        for (count, tag) in [(3, kAudioChannelLayoutTag_DiscreteInOrder | 3), (4, kAudioChannelLayoutTag_Unknown | 4),
                             (4, kAudioChannelLayoutTag_Quadraphonic), (8, kAudioChannelLayoutTag_DiscreteInOrder | 8)] {
            for interleaved in [false, true] {
                for active in [[0], [count - 1], Array(0..<count)] {
                    let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48000, interleaved: interleaved,
                                               channelLayout: AVAudioChannelLayout(layoutTag: tag)!)
                    let convert = try Resampler(format)
                    var data = Data()
                    for part in 0..<12 {
                        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4000)!
                        buffer.frameLength = 4000
                        for channel in 0..<count {
                            for i in 0..<4000 {
                                buffer.floatChannelData![channel][i * buffer.stride] =
                                    active.contains(channel) ? 0.3 * sin(Float(part * 4000 + i) * 0.05) : 0
                            }
                        }
                        data.append(try convert.convert(buffer).0)
                    }
                    data.append(try convert.convert(nil).0)
                    let peak = data.withUnsafeBytes { $0.bindMemory(to: Float.self).map(abs).max()! }
                    precondition(abs(peak - 0.3) < 0.03 && abs(data.count / 4 - 16000) < 100, "\(count) channels, peak \(peak)")
                }
            }
        }
        print("Three or more channels are mixed, not silenced OK")
    }

    /// What the recording gets from several inputs, and whether distortion in one of them is noticed.
    static func inputsInUse() throws {
        /// The sound of each input at a time in seconds, in pieces like those of a real device.
        func record(_ count: Int, seconds: Int = 4, _ sound: (Int, Float) -> Float) throws -> (heard: [Float], clipped: [Bool]) {
            let layout = AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | UInt32(count))!
            let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48000, interleaved: false, channelLayout: layout)
            let convert = try Resampler(format)
            var heard = [Float](), clipped = [Bool]()
            for part in 0..<(seconds * 10) {
                let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4800)!
                buffer.frameLength = 4800
                for channel in 0..<count {
                    let p = buffer.floatChannelData![channel]
                    for i in 0..<4800 { p[i] = sound(channel, Float(part * 4800 + i) / 48000) }
                }
                heard += try convert.convert(buffer).0.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
                clipped.append(convert.clipped)
            }
            return (heard, clipped)
        }
        func tone(_ hz: Float, _ t: Float) -> Float { sin(2 * .pi * (hz * t).truncatingRemainder(dividingBy: 1)) }
        /// Rises and falls three times a second, as syllables do. A hum does not.
        func voice(_ hz: Float, _ t: Float) -> Float { 0.2 * (0.55 + 0.45 * tone(3, t)) * tone(hz, t) }
        /// How much of a tone the last two seconds hold. A whole voice gives 0.11.
        func amount(_ hz: Float, _ sound: [Float]) -> Float {
            let last = sound.suffix(32000)
            var a: Float = 0, b: Float = 0
            for (i, x) in last.enumerated() {
                a += x * tone(hz, Float(i) / 16000)
                b += x * tone(hz, Float(i) / 16000 + 0.25 / hz)
            }
            return 2 * (a * a + b * b).squareRoot() / 32000
        }
        // One person, and an open input that hums louder than the voice. No step where the mix changes.
        let hum = try record(2) { channel, t in channel == 0 ? voice(500, t) : 0.4 * tone(100, t) }.heard
        precondition(amount(500, hum) > 0.1 && amount(100, hum) < 0.02, "voice \(amount(500, hum)), hum \(amount(100, hum))")
        precondition(zip(hum, hum.dropFirst()).map { abs($0 - $1) }.max()! < 0.06)
        // Hiss of three unused inputs stays out.
        func hiss(_ level: Float) -> Float { .random(in: -level...level) }
        let four = try record(4) { channel, t in (channel == 2 && t < 2 ? voice(500, t) : 0) + (channel == 2 ? 0 : hiss(0.02)) }.heard
        let rest = four.suffix(24000)
        precondition((rest.reduce(0) { $0 + $1 * $1 } / 24000).squareRoot() < 0.001, "The input used last keeps its place in a pause")
        // People at different microphones are all heard, one after another and at once.
        let turns = try record(4) { channel, t in channel == (t < 2 ? 0 : 3) ? voice(t < 2 ? 500 : 700, t) : 0.001 * tone(50, t) }.heard
        precondition(amount(700, turns) > 0.09 && amount(500, turns) < 0.01)
        let both = try record(4) { channel, t in channel == 0 ? voice(500, t) : channel == 3 ? voice(700, t + 0.1) : 0 }.heard
        precondition(amount(500, both) > 0.045 && amount(700, both) > 0.045)

        // Distortion shows in the input itself, however the others dilute it.
        func loud(_ t: Float) -> Float { max(-1, min(1, 15 * voice(220, t))) }
        for (count, used) in [(1, 0), (2, 1), (4, 0), (8, 5)] {
            let clipped = try record(count, seconds: 2) { channel, t in channel == used ? loud(t) : hiss(0.001) }.clipped
            precondition(clipped.filter { $0 }.count > 15, "\(count) inputs, \(clipped.filter { $0 }.count) of 20 pieces")
        }
        precondition(try! record(2, seconds: 2) { _, t in 4 * voice(220, t) }.clipped.allSatisfy { !$0 })
        // An input that nobody uses may do what it wants.
        let unused = try record(2) { channel, t in channel == 0 ? voice(500, t) : max(-1, min(1, 3 * tone(100, t))) }
        precondition(unused.clipped.suffix(20).allSatisfy { !$0 })
        print("Several inputs: noise left out, everyone heard, distortion noticed OK")
    }

    static func keyQuestions() throws {
        var asked = 0, allowed = false
        let store = KeyStore { _ in
            asked += 1
            if !allowed { throw Library.Failure.keyRefused }
            return SymmetricKey(size: .bits256)
        }
        for _ in 0..<5 { precondition((try? store.key(create: true)) == nil) }
        precondition(asked == 1)
        allowed = true
        store.retry()
        for _ in 0..<5 { precondition(try! store.key(create: true) != nil) }
        precondition(asked == 2)
        print("Keychain is asked once until the user retries OK")
    }

    static func main() throws {
        microphoneChoice()
        try manyChannels()
        try inputsInUse()
        try keyQuestions()
        soundCheck()
        try recording()
        Language.korean = true
        var meeting = Meeting.sample
        precondition(timestamp(1000 * 60 * 60 * 105 + 62432) == "105:01:02")
        precondition(meeting.participants == ["s1", "s2", "s3"])
        meeting.rename("s1", "  오 \n지은  ")
        precondition(meeting.plainText.components(separatedBy: "오 지은").count == 4)
        precondition(meeting.plainText.hasPrefix("[00:00:01] 오 지은  오늘은"))
        precondition(meeting.plainText.split(separator: "\n").count == meeting.rows.count)
        let share = meeting.speakingShare
        precondition(abs(share.values.reduce(0, +) - 1) < 1e-9 && share["s1"]! > share["s3"]!)
        precondition(meeting.lastSpoke("s3") == 24800 && meeting.lastSpoke("s9") == 0)
        meeting.rename("s1", "")
        precondition(meeting.name("s1") == "화자 1")
        precondition(meeting.name("unknown") == "화자 미확인")
        precondition(SpeechLanguage.codes.count == 14 && SpeechLanguage.codes.allSatisfy { SpeechLanguage.name($0) != $0 })
        precondition(SpeechLanguage.standard(["zh-Hant-TW", "ko-KR"]) == "zh" && SpeechLanguage.standard(["sv-SE", "ko"]) == "auto")
        precondition(SpeechLanguage.name("ja") == "일본어" && SpeechLanguage.standard([]) == "auto")
        Language.korean = false
        precondition(meeting.name("s1") == "Speaker 1" && meeting.name("unknown") == "Unknown speaker")
        precondition(Meeting.sample.name("s1") == "Minseo" && MicError.noDevice.localizedDescription.hasPrefix("Choose"))
        Language.korean = true
        let json = #"{"event":"transcript","rows":[{"start":100,"end":250,"speaker":"s2","text":"네.","overlap":false,"pending":true}],"through":3000}"#
        let msg = try JSONDecoder().decode(Report.self, from: Data(json.utf8))
        precondition(msg.rows?.first?.pending == true && msg.through == 3000)
        print("Transcript, speaker names, UTF-8 export, time and protocol OK")
        for rate in [16000, 44100, 48000, 96000] {
            for channels in [1, 2] {
                let format = AVAudioFormat(standardFormatWithSampleRate: Double(rate), channels: UInt32(channels))!
                let convert = try Resampler(format)
                var data = Data()
                var cursor = 0
                let total = rate * 3
                while cursor < total {
                    let n = min(4096, total - cursor)
                    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: UInt32(n))!
                    buffer.frameLength = UInt32(n)
                    for channel in 0..<channels {
                        let p = buffer.floatChannelData![channel]
                        for i in 0..<n {
                            p[i] = 0.18 * Float(sin(2 * Double.pi * 440 * Double(cursor + i) / Double(rate)))
                        }
                    }
                    let (chunk, level) = try convert.convert(buffer)
                    precondition(level >= 0 && level <= 1)
                    data.append(chunk)
                    cursor += n
                }
                data.append(try convert.convert(nil).0)
                let count = data.count / 4
                let rms = data.withUnsafeBytes { raw -> Double in
                    let floats = raw.bindMemory(to: Float.self)
                    return sqrt(floats.reduce(0.0) { $0 + Double($1 * $1) } / Double(count))
                }
                print("\(rate) Hz, \(channels) channel -> \(count) samples, rms \(rms)")
                precondition(abs(count - 48000) <= 100)
                precondition(rms > 0.08 && rms < 0.25)
            }
        }
        print("Native checks OK")
    }
}
