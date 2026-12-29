import CryptoKit
import Foundation
import Security

/// Runs inside a copy of the finished app, with its signature options and
/// entitlements, to see what macOS really allows.
@main
enum SandboxTests {
    static func python(_ code: String) -> (Int32, String) {
        let child = Process(), out = Pipe()
        child.executableURL = Bundle.main.resourceURL!.appendingPathComponent("python/bin/python3.13")
        child.arguments = ["-I", "-B", "-c", code]
        child.standardOutput = out
        child.standardError = out
        try! child.run()
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        child.waitUntilExit()
        return (child.terminationStatus, text)
    }

    static func main() throws {
        setvbuf(stdout, nil, _IONBF, 0)
        precondition(NSHomeDirectory().contains("/Library/Containers/"), "Not in a sandbox")
        // Neither the app nor its engine can reach any network, not even this Mac.
        let net = socket(AF_INET, SOCK_STREAM, 0)
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = UInt16(9).bigEndian
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(net, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        precondition(net < 0 || (result != 0 && errno == EPERM), "App network: \(errno)")
        let (_, child) = python("""
        import socket, errno
        try:
            socket.create_connection(("127.0.0.1", 9), 2)
            print("open")
        except OSError as e:
            print(errno.errorcode.get(e.errno))
        """)
        precondition(child.contains("EPERM"), "Engine network: \(child)")

        // The files of 0.9 can be read and not changed. The rest of the home folder is closed.
        let old = Migration.oldFolder!
        precondition(!old.path.contains("Containers"))
        if FileManager.default.fileExists(atPath: old.path) {
            _ = try FileManager.default.contentsOfDirectory(atPath: old.path)
            precondition(open(old.appendingPathComponent("sandbox-test").path, O_CREAT | O_WRONLY, 0o600) == -1 && errno == EPERM)
        }
        let home = old.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        precondition((try? FileManager.default.contentsOfDirectory(atPath: home.appendingPathComponent("Documents").path)) == nil)

        // The keychain works from here, and a second look finds the same key.
        let service = "watson.sparrow.hopping.test-" + UUID().uuidString
        let key = try Keychain.key(create: true, service: service)
        defer { SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: service] as CFDictionary) }
        precondition(try! key != nil && Keychain.key(create: false, service: service) == key)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let library = Library(folder: folder) { _ in key }
        let id = UUID()
        try library.save(Record(id: id, started: Date(), length: 1, meeting: Meeting()))
        try library.savePart(Data(count: Library.partLength * 2), id, 0)
        // As when the app opens again after a crash.
        precondition(try! Library(folder: folder) { _ in key }.recover() == 1 && library.audio(id).count > 1000)
        print("Sandbox: no network for app and engine, 0.9 files read-only, keychain and encoding OK")
    }
}
