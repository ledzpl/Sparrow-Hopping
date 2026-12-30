import SwiftUI

/// Shared focus, contrast and clear affordance for both kinds of search.
struct FindField: View {
    let placeholder: String
    @Binding var text: String
    var focused: FocusState<Bool>.Binding
    var shortcut = false

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.secondaryInk).accessibilityHidden(true)
            TextField(placeholder, text: $text).textFieldStyle(.plain).focused(focused)
                .accessibilityLabel(placeholder)
            if !text.isEmpty {
                Button { text = ""; focused.wrappedValue = true } label: {
                    Image(systemName: "xmark.circle.fill").frame(width: 24, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(Color.secondaryInk)
                .accessibilityLabel(L("검색어 지우기", "Clear search"))
            } else if shortcut && !focused.wrappedValue {
                Tag(text: "⌘F").accessibilityHidden(true)
            }
        }
        .font(.system(size: 14)).padding(.leading, 13).padding(.trailing, 8).frame(height: 38)
        .modifier(EntryField(focused: focused.wrappedValue))
        .contentShape(Rectangle()).onTapGesture { focused.wrappedValue = true }
    }
}

struct TranscriptFindBar: View {
    @Binding var query: String
    let find: TranscriptFind
    let step: (Bool) -> Void
    let close: () -> Void
    var focused: FocusState<Bool>.Binding
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        HStack(spacing: 6) {
            FindField(placeholder: L("이름, 발언, 시각 검색", "Find names, words or times"), text: $query, focused: focused)
                .onSubmit { step(false) }
                .onAppear { focused.wrappedValue = true }
            if !query.isEmpty {
                Text(find.matches.isEmpty ? L("결과 없음", "No matches") : "\(find.position + 1) / \(find.matches.count)")
                    .font(.system(size: 13)).monospacedDigit().foregroundStyle(Color.secondaryInk)
                    .padding(.horizontal, 5).fixedSize()
                    .contentTransition(.numericText()).animation(still ? nil : .snappy(duration: 0.2), value: find.position)
            }
            Button { step(true) } label: { Image(systemName: "chevron.up") }
                .accessibilityLabel(L("이전 발언", "Previous match")).help(L("이전 검색 결과 ⇧⌘G", "Previous match ⇧⌘G"))
                .disabled(find.matches.isEmpty)
            Button { step(false) } label: { Image(systemName: "chevron.down") }
                .accessibilityLabel(L("다음 발언", "Next match")).help(L("다음 검색 결과 ⌘G", "Next match ⌘G"))
                .disabled(find.matches.isEmpty)
            Button(L("완료", "Done"), action: close).keyboardShortcut(.cancelAction)
        }
        .buttonStyle(Tool()).frame(maxWidth: 852).padding(.horizontal, 26).padding(.vertical, 6)
        .onExitCommand { close() }
    }
}

/// Use the same localized comparison as search, including composed Korean text.
func highlighted(_ text: String, matching query: String) -> AttributedString {
    let phrase = query.trimmingCharacters(in: .whitespacesAndNewlines)
    return highlighted(text, matchingAny: phrase.isEmpty ? [] : [phrase])
}

func highlighted(_ text: String, matchingAny words: [String]) -> AttributedString {
    var result = AttributedString(text)
    for word in words where !word.isEmpty {
        var from = text.startIndex
        while from < text.endIndex,
              let match = text[from...].localizedStandardRange(of: word), match.upperBound > from {
            if let range = Range(match, in: result) {
                result[range].backgroundColor = Color.searchMark
                result[range].foregroundColor = Color.ink
            }
            from = match.upperBound
        }
    }
    return result
}

enum ReadingSize: Int, CaseIterable {
    case small = 15, standard = 17, large = 20, extraLarge = 24

    static let key = "transcriptReadingSize"

    var title: String {
        switch self {
        case .small: return L("작게", "Small")
        case .standard: return L("기본", "Default")
        case .large: return L("크게", "Large")
        case .extraLarge: return L("아주 크게", "Extra Large")
        }
    }
}

struct ReadingSizeMenu: View {
    @AppStorage(ReadingSize.key) private var size = ReadingSize.standard

    var body: some View {
        let label = L("전문 글자 크기", "Transcript text size")
        Menu {
            Picker(label, selection: $size) {
                ForEach(ReadingSize.allCases, id: \.self) { choice in
                    Text(choice.title).tag(choice)
                }
            }.labelsHidden().pickerStyle(.inline)
        } label: {
            Label(label, systemImage: "textformat.size").labelStyle(.iconOnly)
        }
        .menuStyle(.button).menuIndicator(.hidden).buttonStyle(BarButton(iconOnly: true, grouped: true))
        .help(label).accessibilityLabel(label).accessibilityValue(size.title)
    }
}
