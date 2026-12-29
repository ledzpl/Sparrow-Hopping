import CommonCrypto
import CryptoKit
import Foundation

/// The meeting key, sealed with a password the user chooses. Without the key in
/// the keychain or this file, no kept meeting can ever be opened again.
struct KeyBackup: Codable {
    enum Failure: Error { case password, format }
    static let shortest = 10

    private var version = 1
    private var salt: Data
    private var rounds: UInt32
    private var box: Data
    private static let purpose = Data("Sparrow Hopping key backup 1".utf8)

    static func seal(_ key: SymmetricKey, password: String, rounds: UInt32 = 600_000) throws -> Data {
        let salt = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        let box = try AES.GCM.seal(key.withUnsafeBytes { Data($0) }, using: stretch(password, salt, rounds), authenticating: purpose)
        return try JSONEncoder().encode(KeyBackup(salt: salt, rounds: rounds, box: box.combined!))
    }

    static func open(_ data: Data, password: String) throws -> SymmetricKey {
        guard let saved = try? JSONDecoder().decode(KeyBackup.self, from: data), saved.version == 1,
              (1000...10_000_000).contains(saved.rounds), let box = try? AES.GCM.SealedBox(combined: saved.box) else { throw Failure.format }
        guard let key = try? AES.GCM.open(box, using: stretch(password, saved.salt, saved.rounds), authenticating: purpose),
              key.count == 32 else { throw Failure.password }
        return SymmetricKey(data: key)
    }

    private static func stretch(_ password: String, _ salt: Data, _ rounds: UInt32) throws -> SymmetricKey {
        // The same Korean text can be typed in two encodings.
        let words = Array(password.precomposedStringWithCanonicalMapping.utf8).map { CChar(bitPattern: $0) }
        var out = [UInt8](repeating: 0, count: 32)
        let status = salt.withUnsafeBytes {
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), words, words.count, $0.bindMemory(to: UInt8.self).baseAddress, salt.count,
                                 CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), rounds, &out, out.count)
        }
        guard status == kCCSuccess else { throw Failure.format }
        return SymmetricKey(data: out)
    }
}
