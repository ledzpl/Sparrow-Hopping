import Foundation

struct Runtime {
    let home: URL
    let resources: URL

    init(home: URL? = nil, resources: URL? = nil) {
        let root = home ?? Bundle.main.resourceURL!
        self.home = root
        self.resources = resources ?? root.appendingPathComponent("engine", isDirectory: true)
    }

    var python: URL { home.appendingPathComponent("python/bin/python3.13") }
    var models: URL { home.appendingPathComponent("models", isDirectory: true) }
    var installed: Bool {
        let files = FileManager.default
        return files.isExecutableFile(atPath: python.path)
            && files.isReadableFile(atPath: resources.appendingPathComponent("main.py").path)
            && ["cohere-transcribe-2.0-Q8_0.gguf", "community-1/config.yaml", "community-1/tensors.json",
                "community-1/segmentation/pytorch_model.bin", "community-1/embedding/pytorch_model.bin",
                "community-1/plda/plda.npz", "community-1/plda/xvec_transform.npz"]
                .allSatisfy { files.isReadableFile(atPath: models.appendingPathComponent($0).path) }
    }
}

final class Engine {
    private let runtime: Runtime
    private var process: Process?
    private var input: Pipe?
    private var cancelled = false
    private let onReport: (Report) -> Void

    init(_ runtime: Runtime, onReport: @escaping (Report) -> Void) {
        self.runtime = runtime
        self.onReport = onReport
    }

    var writer: FileHandle? { input?.fileHandleForWriting }

    private func error(_ text: String) {
        onReport(Report(event: "error", message: text))
    }

    func cancel() {
        cancelled = true
        if let process, process.isRunning { process.terminate() }
        try? writer?.close()
    }

    func start(mode: String = "live", maxSpeakers: Int = 0) {
        let child = Process()
        child.executableURL = runtime.python
        child.currentDirectoryURL = runtime.home
        child.arguments = ["-I", "-B", "-u", runtime.resources.appendingPathComponent("main.py").path,
                           mode, runtime.models.path, "--max-speakers", String(maxSpeakers)]
        let stdin = Pipe(), stdout = Pipe()
        input = stdin
        child.standardInput = stdin
        child.standardOutput = stdout
        child.standardError = FileHandle.nullDevice
        // The child has no dependency on Homebrew, the old venv or login tokens.
        child.environment = [
            "PATH": "/usr/bin:/bin",
            "LANG": "en_US.UTF-8",
            "SPARROW_LANGUAGE": L("ko", "en"),
            "TMPDIR": FileManager.default.temporaryDirectory.path,
            "HF_HUB_OFFLINE": "1",
            "PYANNOTE_METRICS_ENABLED": "0"
        ]
        process = child
        do {
            try child.run()
            if mode == "check" { try stdin.fileHandleForWriting.close() }
        } catch {
            if child.isRunning { child.terminate() }
            self.error(L("내장 음성 엔진을 열지 못했습니다. ZIP을 완전히 풀고 \(AppName.display) 앱을 실행해 주세요.", "Couldn't open the built-in speech engine. Fully unzip the download, then open \(AppName.display)."))
            return
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let reader = stdout.fileHandleForReading
            var buffer = Data()
            var terminal = false
            while true {
                let chunk = reader.availableData
                if chunk.isEmpty { break }
                buffer.append(chunk)
                while let index = buffer.firstIndex(of: 10) {
                    let line = buffer.prefix(upTo: index)
                    buffer.removeSubrange(...index)
                    guard let event = try? JSONDecoder().decode(Report.self, from: line) else { continue }
                    if ["checked", "final", "error"].contains(event.event) { terminal = true }
                    DispatchQueue.main.async { [weak self] in
                        guard let self, !self.cancelled else { return }
                        self.onReport(event)
                    }
                }
            }
            child.waitUntilExit()
            if !terminal {
                DispatchQueue.main.async { [weak self] in
                    guard let self, !self.cancelled else { return }
                    let code = child.terminationStatus
                    self.error(L("내장 음성 엔진이 중단됐습니다 (종료 코드 \(code)). 다른 앱을 닫고 내장 모델을 점검해 주세요.", "The built-in speech engine stopped (exit code \(code)). Close other apps and check the built-in models."))
                }
            }
        }
    }
}
