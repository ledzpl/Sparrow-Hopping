import Foundation

/// A small local log for finding out why something failed on another Mac. It
/// holds events and codes, never names, words, sound or full paths.
final class Diagnostics {
    static let shared = Diagnostics()
    private let queue = DispatchQueue(label: "diagnostics", qos: .utility)
    private var file: URL?
    private static let limit = 512 * 1024

    /// Until the app opens it, nothing is written. Tests never touch the real log.
    func open(_ folder: URL) {
        queue.sync {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            file = folder.appendingPathComponent("diagnostics.log")
        }
        let info = Bundle.main.infoDictionary ?? [:]
        note("open \(info["CFBundleShortVersionString"] ?? "?") (\(info["CFBundleVersion"] ?? "?"), \(info["SparrowCommit"] ?? "?")) "
             + "macOS \(ProcessInfo.processInfo.operatingSystemVersionString), \(ProcessInfo.processInfo.physicalMemory >> 30) GB, \(Self.chip)")
    }

    func note(_ text: String) {
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(Self.clean(text))\n"
        queue.async { [self] in
            guard let file else { return }
            let files = FileManager.default
            if let size = try? files.attributesOfItem(atPath: file.path)[.size] as? Int, size > Self.limit {
                let old = file.appendingPathExtension("old")
                try? files.removeItem(at: old)
                try? files.moveItem(at: file, to: old)
            }
            if !files.fileExists(atPath: file.path) {
                files.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
            }
            guard let handle = try? FileHandle(forWritingTo: file) else { return }
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(line.utf8))
        }
    }

    var contents: Data {
        queue.sync {
            guard let file else { return Data() }
            return ((try? Data(contentsOf: file.appendingPathExtension("old"))) ?? Data()) + ((try? Data(contentsOf: file)) ?? Data())
        }
    }

    /// The name of a case or codes. A description could contain a path.
    static func reason(_ error: Error) -> String {
        if error is MicError || error is Library.Failure { return "\(error)" }
        let error = error as NSError
        let cause = error.userInfo[NSUnderlyingErrorKey] as? NSError
        return "\(error.domain) \(error.code)" + (cause.map { " (\(reason($0)))" } ?? "")
    }

    static func clean(_ text: String) -> String {
        text.replacingOccurrences(of: #"/Users/[^/\s]+"#, with: "~", options: .regularExpression)
    }

    /// Only lines the engine's own code or native libraries print about themselves.
    static func engineLines(_ raw: Data) -> [String] {
        let known = ["sparrow:", "ggml_", "GGML_", "Fatal Python error", "Current thread", "Thread 0x", "  File ", "libc++abi", "Assertion failed"]
        let lines = String(decoding: raw, as: UTF8.self).split(separator: "\n").map(String.init)
        let ours = lines.filter { (line: String) -> Bool in
            if line.contains("compile_pipeline") { return false }
            return known.contains { line.hasPrefix($0) }
        }
        return ours.suffix(40).map { String($0.prefix(300)) }
    }

    private static var chip: String {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        var name = [CChar](repeating: 0, count: max(1, size))
        sysctlbyname("machdep.cpu.brand_string", &name, &size, nil, 0)
        return String(cString: name)
    }
}
