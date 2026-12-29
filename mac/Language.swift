import Foundation

enum Language {
    /// Korean or English, whichever comes first in macOS settings (or in the
    /// per-app language setting). A Mac that uses neither gets English.
    static var korean: Bool = {
        let known = Locale.preferredLanguages.map(code).first { ["ko", "en"].contains($0) }
        return known == "ko"
    }()

    /// "zh" for "zh-Hant-TW".
    static func code(_ identifier: String) -> String {
        let end = identifier.firstIndex { "-_".contains($0) } ?? identifier.endIndex
        return identifier[..<end].lowercased()
    }
}

/// Both wordings sit side by side where they are used.
func L(_ korean: @autoclosure () -> String, _ english: @autoclosure () -> String) -> String {
    Language.korean ? korean() : english()
}

/// What people speak in the meeting, which need not be the language on screen.
enum SpeechLanguage {
    static let key = "speechLanguage"
    static let auto = "auto"
    /// The languages of the bundled Cohere model, the same as in engine/models.py.
    static let codes = ["ko", "en", "ja", "zh", "fr", "de", "it", "es", "pt", "el", "nl", "pl", "vi", "ar"]

    /// The language this Mac is used in is the best first guess.
    static func standard(_ preferred: [String] = Locale.preferredLanguages) -> String {
        guard let first = preferred.first else { return auto }
        let code = Language.code(first)
        return codes.contains(code) ? code : auto
    }

    static func saved(in store: UserDefaults = .standard) -> String {
        store.string(forKey: key).flatMap { $0 == auto || codes.contains($0) ? $0 : nil } ?? standard()
    }

    static func name(_ code: String) -> String {
        code == auto ? L("자동 감지", "Detect")
            : Locale(identifier: L("ko", "en")).localizedString(forLanguageCode: code) ?? code
    }
}
