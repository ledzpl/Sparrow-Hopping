import Foundation

enum Language {
    /// Korean or English, whichever comes first in macOS settings (or in the
    /// per-app language setting). A Mac that uses neither gets English.
    static var korean = Locale.preferredLanguages.lazy
        .map { $0.lowercased().prefix { $0 != "-" && $0 != "_" } }
        .first { $0 == "ko" || $0 == "en" } == "ko"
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
        preferred.first.map { String($0.lowercased().prefix { $0 != "-" && $0 != "_" }) }
            .flatMap { codes.contains($0) ? $0 : nil } ?? auto
    }

    static func saved(in store: UserDefaults = .standard) -> String {
        store.string(forKey: key).flatMap { $0 == auto || codes.contains($0) ? $0 : nil } ?? standard()
    }

    static func name(_ code: String) -> String {
        code == auto ? L("자동 감지", "Detect")
            : Locale(identifier: L("ko", "en")).localizedString(forLanguageCode: code) ?? code
    }
}
