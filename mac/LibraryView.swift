import SwiftUI

/// Every meeting kept on this Mac, newest first.
struct LibraryView: View {
    @ObservedObject var session: Session
    @Binding var query: String
    @Binding var position: UUID?
    @Environment(\.windowLayout) private var layout
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.onScreen) private var onScreen
    @ViewState private var deleting: Library.Entry?
    @FocusState private var focused: Bool
    static let listKey = "meetingsAsList"
    @AppStorage(LibraryView.listKey) private var asList = false

    // A narrow window always uses a row, without losing the user's choice.
    private var gallery: Bool { !layout.narrow && !asList }

    var body: some View {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let found = session.entries.filter { $0.contains(words) }
        // Rows and the count settle into place only where someone sees them.
        let settle: Animation? = still || !onScreen ? nil : .smooth(duration: 0.3)
        VStack(spacing: 0) {
            WindowBar(title: AppName.display) {
                if !session.entries.isEmpty {
                    Button { session.exportAll() } label: {
                        Label(session.exporting ? L("내보내는 중…", "Exporting…") : L("모두 내보내기", "Export All"), systemImage: "square.and.arrow.up")
                    }.buttonStyle(BarButton(iconOnly: layout.narrow)).disabled(session.exporting)
                        .help(L("모든 전문과 녹음을 폴더에 저장. 암호화되지 않습니다.", "Save every transcript and recording in a folder, unencrypted."))
                }
                Button(L("완료", "Done")) { session.closeLibrary() }
                    .buttonStyle(Action(compact: true)).keyboardShortcut(.cancelAction)
            }
            if !session.entries.isEmpty && !session.error.isEmpty { AlertLine(text: session.error).padding(16) }
            if session.entries.isEmpty {
                empty
            } else {
                HStack(alignment: .center, spacing: 12) {
                    Text(L("회의록", "Meetings")).font(.display(layout.short ? 26 : 32)).tracking(-0.7).accessibilityAddTraits(.isHeader)
                    Text("\(found.count)").font(.display(14, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(Color.leaf).padding(.horizontal, 8).frame(minWidth: 28).frame(height: 28)
                        .background(Color.panel.opacity(0.84), in: Capsule())
                        .contentTransition(.numericText(value: Double(found.count)))
                        .animation(settle, value: found.count)
                        .accessibilityLabel(L("회의록 \(found.count)개", "\(found.count) meetings"))
                    Spacer()
                    if !layout.narrow { viewPicker }
                    FindField(placeholder: L("날짜, 이름, 발언 검색", "Search dates, names and words"),
                              text: $query, focused: $focused, shortcut: true)
                        .frame(maxWidth: layout.narrow ? 305 : 352)
                        .onReceive(NotificationCenter.default.publisher(for: AppMenu.find)) { _ in focused = true }
                }
                .frame(maxWidth: 904).padding(.horizontal, layout.narrow ? 24 : 40)
                .padding(.top, layout.short ? 10 : 19).padding(.bottom, layout.short ? 8 : 14)
                if found.isEmpty {
                    noResults
                } else {
                    ScrollView {
                        Group {
                            if gallery {
                                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 20), count: 2),
                                          spacing: layout.short ? 14 : 20) {
                                    items(found, words: words)
                                }
                                .scrollTargetLayout()
                            } else {
                                LazyVStack(spacing: 2) { items(found, words: words) }
                                    .scrollTargetLayout()
                                    .padding(6).modifier(Surface(radius: 25))
                            }
                        }
                        .animation(settle, value: found.map(\.id))
                        .frame(maxWidth: 912).padding(.horizontal, layout.narrow ? 14 : 36)
                        .padding(.top, 8).padding(.bottom, 28)
                        .frame(maxWidth: .infinity)
                    }
                    // Re-anchor to the same meeting instead of carrying a pixel
                    // offset across rows of different heights.
                    .scrollPosition(id: $position, anchor: .top)
                    .scrollBounceBehavior(.basedOnSize)
                    .id(gallery)
                }
            }
        }
        .onChange(of: query) { _, _ in position = found.first?.id }
        .foregroundStyle(Color.ink).background(alignment: .top) {
            GeometryReader { area in
                let empty = session.entries.isEmpty
                Sky(style: empty ? .welcome : .wash)
                    .frame(height: empty ? area.size.height : area.size.height * 0.62)
            }
        }
        .background(Color.canvas)
        .alert(L("이 회의록을 삭제할까요?", "Delete this meeting?"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { entry in
            Button(L("취소", "Cancel"), role: .cancel) {}
            Button(L("삭제", "Delete"), role: .destructive) { session.delete(entry) }
        } message: { entry in
            Text((entry.record.map { $0.title + "\n" } ?? "")
                 + (entry.waiting ? L("아직 복구하지 못한 녹음이 있습니다. 전문과 함께 되돌릴 수 없게 삭제합니다.", "This meeting has a recording that isn't recovered yet. It is deleted for good, together with the transcript.")
                    : L("전문과 녹음을 되돌릴 수 없게 삭제합니다.", "The transcript and recording can't be recovered.")))
        }
    }

    private var viewPicker: some View {
        BarGroup {
            let grid = L("표지 보기", "Gallery view")
            let list = L("목록 보기", "List view")
            Button { asList = false } label: { Label(grid, systemImage: "square.grid.2x2") }
                .buttonStyle(BarButton(selected: !asList, iconOnly: true, grouped: true))
                .keyboardShortcut("1").help(grid + " ⌘1").accessibilityAddTraits(asList ? [] : .isSelected)
            Button { asList = true } label: { Label(list, systemImage: "list.bullet") }
                .buttonStyle(BarButton(selected: asList, iconOnly: true, grouped: true))
                .keyboardShortcut("2").help(list + " ⌘2").accessibilityAddTraits(asList ? .isSelected : [])
        }
    }

    private func items(_ found: [Library.Entry], words: [String]) -> some View {
        ForEach(found) { entry in
            RecordItem(entry: entry, words: words, gallery: gallery, last: found.last?.id == entry.id,
                       open: { session.open(entry) }, delete: { deleting = entry })
                .id(entry.id)
        }
    }

    private var noResults: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass").font(.system(size: 34, weight: .light)).foregroundStyle(Color.secondaryInk)
            Text(L("검색 결과가 없습니다", "No results")).font(.display(21, weight: .semibold))
            Button(L("모든 회의록 보기", "Show All Meetings")) { query = "" }.buttonStyle(Outline())
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var empty: some View {
        GeometryReader { area in
            ScrollView {
                VStack(spacing: 12) {
                    WaitingWire(names: [], clearance: layout.short ? 69 : 93)
                        .frame(height: area.size.height * 0.52)
                    if session.listing {
                        ProgressView().controlSize(.small).accessibilityLabel(L("회의록 불러오는 중", "Loading meetings"))
                    } else if session.error.isEmpty {
                        Text(L("아직 회의록이 없습니다", "No meetings yet")).font(.display(layout.short ? 26 : 32))
                            .accessibilityAddTraits(.isHeader)
                        Text(L("회의를 마치면 전문과 녹음을 암호화해 여기에 보관합니다.", "After a meeting, its encrypted transcript and recording appear here."))
                            .font(.system(size: 15)).foregroundStyle(Color.secondaryInk)
                        Button(L("회의 준비하기", "Set Up a Meeting")) { session.closeLibrary() }
                            .buttonStyle(Action()).padding(.top, 14)
                    } else {
                        AlertLine(text: session.error).frame(maxWidth: 480)
                        Button(L("다시 시도", "Try Again")) { session.showLibrary() }.buttonStyle(Outline())
                    }
                }
                .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.bottom, 32)
            }.scrollBounceBehavior(.basedOnSize)
        }
    }
}

extension Library.Entry {
    func contains(_ words: [String]) -> Bool {
        guard !words.isEmpty else { return true }
        guard let record else { return false }
        let title = record.title
        let meeting = record.meeting
        let names = meeting.participants.map(meeting.name)
        return words.allSatisfy { word in
            title.localizedStandardContains(word) || names.contains { $0.localizedStandardContains(word) }
                || meeting.rows.contains { row in
                    row.text.localizedStandardContains(word)
                        || (word.first?.isNumber == true && timestamp(row.start).contains(word))
                        || (row.speaker == "unknown" && meeting.name(row.speaker).localizedStandardContains(word))
                }
        }
    }
}

extension Meeting {
    /// Keep a hit visible even if it is near the end of a very long remark.
    func excerpt(for words: [String]) -> String {
        let first = rows.first?.text ?? ""
        guard !words.isEmpty else { return first }
        let times = words.filter { $0.first?.isNumber == true }
        for row in rows {
            for word in words {
                guard let match = row.text.localizedStandardRange(of: word) else { continue }
                guard let start = row.text.index(match.lowerBound, offsetBy: -10, limitedBy: row.text.startIndex),
                      start > row.text.startIndex else { return row.text }
                // Avoid an orphaned syllable if a word starts only a little earlier.
                let prefix = row.text[..<start].suffix(5)
                if let space = prefix.lastIndex(where: \.isWhitespace) {
                    return "…" + row.text[row.text.index(after: space)...]
                }
                return prefix.startIndex == row.text.startIndex ? row.text : "…" + row.text[start...]
            }
            if !times.isEmpty {
                let stamp = timestamp(row.start)
                if times.contains(where: stamp.contains) { return stamp + "  " + row.text }
            }
        }
        return first
    }
}

private struct RecordItem: View {
    let entry: Library.Entry
    let words: [String]
    let gallery: Bool
    let last: Bool
    let open: () -> Void
    let delete: () -> Void
    @ViewState private var hovered = false
    @Environment(\.windowLayout) private var layout
    @ViewState private var overDelete = false
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.colorSchemeContrast) private var contrast

    private var awake: Bool { entry.record != nil && hovered && !overDelete }

    var body: some View {
        Group {
            if gallery {
                let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
                item
                    .clipShape(shape)
                    .overlay(alignment: .bottomTrailing) {
                        deleteButton.padding(.bottom, 10).padding(.trailing, 12)
                    }
                    .modifier(Surface(radius: 22))
                    .overlay(shape.strokeBorder(Color.leaf.opacity(awake ? 0.50 : 0)).allowsHitTesting(false))
                    .shadow(color: .ink.opacity(awake ? 0.09 : 0), radius: 9, y: 4)
                    .offset(y: awake && !still ? -2 : 0)
            } else {
                HStack(spacing: layout.narrow ? 7 : 12) {
                    item
                    deleteButton
                }
                .padding(.leading, layout.narrow ? 8 : 14).padding(.trailing, layout.narrow ? 5 : 11)
                .background(awake ? Color.leaf.opacity(0.06) : .clear,
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(alignment: .bottom) {
                    if !last { Rule().padding(.leading, layout.narrow ? 124 : 180).padding(.trailing, 16) }
                }
            }
        }
        .onHover { hovered = $0 }
        .animation(still ? nil : .spring(duration: 0.24, bounce: 0.15), value: awake)
        .contextMenu {
            if entry.record != nil { Button(L("열기", "Open"), action: open) }
            Button(L("삭제…", "Delete…"), role: .destructive, action: delete)
        }
    }

    @ViewBuilder private var item: some View {
        if let record = entry.record {
            let people = record.meeting.participants
            let arrangement = gallery ? AnyLayout(VStackLayout(spacing: 0))
                                      : AnyLayout(HStackLayout(spacing: layout.narrow ? 14 : 22))
            Button(action: open) {
                arrangement {
                    MeetingCover(record: record, people: people, hasAudio: entry.hasAudio, awake: awake, gallery: gallery)
                    summary(record, people: people.map(record.meeting.name))
                        .padding(.horizontal, gallery ? 18 : 0).padding(.vertical, gallery ? 16 : 0)
                    if !gallery {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(awake ? Color.leaf : Color.secondaryInk)
                            .offset(x: awake && !still ? 3 : 0)
                    }
                }
                .padding(.vertical, gallery ? 0 : layout.short ? 10 : 15).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(L("회의록 열기", "Open meeting"))
        } else {
            let arrangement = gallery ? AnyLayout(VStackLayout(spacing: 16)) : AnyLayout(HStackLayout(spacing: 22))
            arrangement {
                Image(systemName: "exclamationmark.lock").font(.system(size: 28)).foregroundStyle(Color.caution)
                    .frame(width: layout.narrow ? 102 : 144).accessibilityHidden(true)
                VStack(alignment: gallery ? .center : .leading, spacing: 5) {
                    Text(L("열 수 없는 회의록", "Meeting can’t be opened")).font(.system(size: 15, weight: .semibold))
                    Text(entry.newer ? L("더 새로운 버전의 앱으로 만든 회의록입니다. 앱을 업데이트해 주세요.", "Made with a later version of the app. Update the app to open it.")
                         : L("파일이 손상되었거나 이 Mac의 암호 키로 만든 것이 아닙니다.", "The file is damaged or was made with a different key."))
                        .font(.system(size: 13)).foregroundStyle(Color.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(gallery ? .center : .leading)
                .frame(maxWidth: .infinity, alignment: gallery ? .center : .leading)
            }
            .padding(.horizontal, gallery ? 34 : 0).padding(.vertical, gallery ? 42 : 20)
            .frame(minHeight: gallery ? (layout.short ? 204 : 248) : nil)
        }
    }

    private var deleteButton: some View {
        Button(action: delete) {
            Image(systemName: "trash").foregroundStyle(overDelete ? Color.stopRed : Color.secondaryInk)
                .frame(width: 30, height: 30).contentShape(Rectangle())
                .background(overDelete ? Color.stopRed.opacity(0.09) : .clear, in: Circle())
        }
        .buttonStyle(.plain).onHover { overDelete = $0 }
        .opacity(hovered || contrast == .increased ? 1 : 0.75)
        .help(L("회의록 삭제", "Delete meeting"))
        .accessibilityLabel(L("삭제", "Delete") + (entry.record.map { " " + $0.title } ?? ""))
    }

    private func summary(_ record: Record, people: [String]) -> some View {
        let preview = record.meeting.excerpt(for: words)
        return VStack(alignment: .leading, spacing: layout.short ? 6 : 8) {
            HStack(spacing: 0) {
                Text(highlighted(record.title, matchingAny: words))
                    .font(.display(layout.narrow ? 16 : 18, weight: .semibold)).monospacedDigit()
                    .lineLimit(1).allowsTightening(true).minimumScaleFactor(0.80)
                    .help(record.title)
                Spacer(minLength: 8)
                Label(timestamp(record.length), systemImage: entry.hasAudio ? "waveform" : entry.waiting ? "waveform.badge.exclamationmark" : "clock")
                    .font(.display(12, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(entry.hasAudio ? Color.leaf : entry.waiting ? Color.caution : Color.secondaryInk).fixedSize()
                    .help(entry.hasAudio ? L("녹음 있음", "Has a recording") : withoutSound)
                    .accessibilityLabel((entry.hasAudio ? L("녹음 있음", "Recording available") : withoutSound) + " " + timestamp(record.length))
            }
            if gallery || !preview.isEmpty {
                Text(highlighted(preview, matchingAny: words))
                    .font(.system(size: layout.narrow ? 14 : 15))
                    .lineLimit(gallery && !layout.short ? 2 : 1).lineSpacing(3)
                    .frame(height: gallery ? (layout.short ? 19 : 40) : nil, alignment: .top)
            }
            HStack(spacing: 8) {
                Image(systemName: "person.2").font(.system(size: 12, weight: .medium)).accessibilityHidden(true)
                Text(highlighted(people.isEmpty ? L("확인된 화자 없음", "No identified speakers") : people.joined(separator: "  ·  "), matchingAny: words))
                    .font(.system(size: 13, weight: .medium)).lineLimit(1)
                Spacer(minLength: 0)
                if !record.meeting.rows.isEmpty {
                    SpeechStrip(rows: record.meeting.rows, length: record.length, height: 5)
                        .frame(width: gallery ? 68 : layout.narrow ? 75 : 112)
                }
            }.foregroundStyle(Color.secondaryInk).padding(.trailing, gallery ? 32 : 0)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var withoutSound: String {
        entry.waiting ? L("아직 복구하지 못한 녹음 있음", "Recording not recovered yet") : L("전문만 저장됨", "Transcript only")
    }
}

/// The start time sets the light on the water. A meeting can be recognized
/// without loading its audio or saving a separate image of its participants.
private struct MeetingCover: View {
    let record: Record
    let people: [String]
    let hasAudio: Bool
    let awake: Bool
    let gallery: Bool
    @Environment(\.windowLayout) private var layout
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let night = Sky.night(record.started)
        let width: CGFloat = layout.narrow ? 102 : 144
        let height: CGFloat = gallery ? (layout.short ? 102 : 124) : layout.narrow ? 65 : layout.short ? 72 : 83
        let size = gallery ? height * 0.63 : min(width / CGFloat(max(2, min(people.count, 3))) * 0.9, height * 0.65)
        let shape = RoundedRectangle(cornerRadius: gallery ? 0 : layout.narrow ? 12 : 16, style: .continuous)
        ZStack {
            Sky(style: .miniature, date: record.started)
                .overlay(Color.black.opacity(scheme == .dark && !night ? 0.23 : 0))
            if people.isEmpty {
                Image(systemName: hasAudio ? "waveform" : "text.alignleft")
                    .font(.system(size: 20, weight: .medium)).foregroundStyle(Color.ink)
            } else {
                Rectangle().fill(Color.wire.opacity(0.78)).frame(height: gallery ? 1.6 : 1)
                    .offset(y: height * 0.21)
                HStack(spacing: gallery ? size * 0.13 : -size * 0.07) {
                    ForEach(people.prefix(3), id: \.self) { uid in
                        Sparrow(color: .speaker(uid, scarf: true), size: size, happy: awake,
                                facingLeft: uid == people.prefix(3).last && people.count > 1)
                    }
                }.offset(y: height * 0.21 - size * 0.485)
            }
        }
        .environment(\.colorScheme, night ? .dark : .light)
        .frame(width: gallery ? nil : width, height: height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.42), .white.opacity(0.04), .black.opacity(0.12)],
                                                   startPoint: .top, endPoint: .bottom), lineWidth: gallery ? 0 : 1))
        .shadow(color: .black.opacity(gallery ? 0 : scheme == .dark ? 0.3 : 0.11), radius: 4, y: 2)
        .accessibilityHidden(true)
    }
}
