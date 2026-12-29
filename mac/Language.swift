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
