import SwiftUI

/// Every meeting kept on this Mac, newest first.
struct LibraryView: View {
    @ObservedObject var session: Session
    @Binding var query: String
    @Binding var position: UUID?
    @Environment(\.windowLayout) private var layout
    @ViewState private var deleting: Library.Entry?
    @FocusState private var focused: Bool

    var body: some View {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let found = session.entries.filter { $0.contains(words) }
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
                HStack(alignment: .center, spacing: 10) {
                    Text(L("회의록", "Meetings")).font(.display(layout.short ? 27 : 32)).accessibilityAddTraits(.isHeader)
                    Text("\(found.count)").font(.display(15, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(Color.leaf).padding(.horizontal, 8).frame(minWidth: 28).frame(height: 28)
                        .background(Color.panel.opacity(0.84), in: Capsule())
                        .accessibilityLabel(L("회의록 \(found.count)개", "\(found.count) meetings"))
                    Spacer()
                    FindField(placeholder: L("날짜, 이름, 발언 검색", "Search dates, names and words"),
                              text: $query, focused: $focused, shortcut: true)
                        .frame(maxWidth: layout.narrow ? 305 : 352)
                        .onReceive(NotificationCenter.default.publisher(for: AppMenu.find)) { _ in focused = true }
                }
                .frame(maxWidth: 838).padding(.horizontal, layout.narrow ? 26 : 48).padding(.vertical, layout.short ? 13 : 25)
                if found.isEmpty {
                    noResults
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(found) { entry in
                                RecordRow(entry: entry, words: words, last: found.last?.id == entry.id, open: { session.open(entry) },
                                          delete: { deleting = entry }).id(entry.id)
                            }
                        }
                        .scrollTargetLayout()
                        .padding(6).modifier(Surface(radius: 24))
                        .frame(maxWidth: 880).padding(.horizontal, layout.narrow ? 14 : 30).padding(.top, 3).padding(.bottom, 32)
                        .frame(maxWidth: .infinity)
                    }
                    .scrollPosition(id: $position).scrollBounceBehavior(.basedOnSize)
                }
            }
        }
        .onChange(of: query) { _, _ in position = found.first?.id }
        .foregroundStyle(Color.ink).background(alignment: .top) {
            GeometryReader { area in
                let empty = session.entries.isEmpty
                Sky(compact: !empty, centered: !empty).frame(height: empty ? area.size.height * 0.7 : 206)
            }
        }
        .background(Color.canvas)
        .alert(L("이 회의록을 삭제할까요?", "Delete this meeting?"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { entry in
            Button(L("취소", "Cancel"), role: .cancel) {}
            Button(L("삭제", "Delete"), role: .destructive) { session.delete(entry) }
        } message: { entry in
            Text((entry.record.map { $0.title + "\n" } ?? "") + L("전문과 녹음을 되돌릴 수 없게 삭제합니다.", "The transcript and recording can't be recovered."))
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
                return "…" + row.text[start...]
            }
            if !times.isEmpty {
                let stamp = timestamp(row.start)
                if times.contains(where: stamp.contains) { return stamp + "  " + row.text }
            }
        }
        return first
    }
}

private struct RecordRow: View {
    let entry: Library.Entry
    let words: [String]
    let last: Bool
    let open: () -> Void
    let delete: () -> Void
    @ViewState private var hovered = false
    @Environment(\.windowLayout) private var layout
    @ViewState private var overDelete = false

    var body: some View {
        HStack(spacing: layout.narrow ? 8 : 13) {
            if let record = entry.record {
                let people = record.meeting.participants
                Button(action: open) {
                    HStack(spacing: layout.narrow ? 13 : 21) {
                        miniature(record, people: people)
                        summary(record, people: people.map(record.meeting.name))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.secondaryInk)
                    }
                    .padding(.vertical, layout.short ? 13 : 18).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: 22) {
                    Image(systemName: "exclamationmark.lock").font(.system(size: 24)).foregroundStyle(Color.caution)
                        .frame(width: layout.narrow ? 88 : 126).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(L("열 수 없는 회의록", "Meeting can’t be opened")).font(.system(size: 15, weight: .semibold))
                        Text(entry.newer ? L("더 새로운 버전의 앱으로 만든 회의록입니다. 앱을 업데이트해 주세요.", "Made with a later version of the app. Update the app to open it.")
                             : L("파일이 손상되었거나 이 Mac의 암호 키로 만든 것이 아닙니다.", "The file is damaged or was made with a different key."))
                            .font(.system(size: 13)).foregroundStyle(Color.secondaryInk)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.padding(.vertical, 20)
            }
            Rule(vertical: true).frame(height: 22)
            Button(action: delete) {
                Image(systemName: "trash").foregroundStyle(overDelete ? Color.stopRed : Color.secondaryInk)
                    .frame(width: 30, height: 30).contentShape(Rectangle())
                    .background(overDelete ? Color.stopRed.opacity(0.09) : .clear, in: Circle())
            }
            .buttonStyle(.plain).onHover { overDelete = $0 }
            .help(L("회의록 삭제", "Delete meeting"))
            .accessibilityLabel(L("삭제", "Delete") + (entry.record.map { " " + $0.title } ?? ""))
        }
        .padding(.leading, layout.narrow ? 11 : 17).padding(.trailing, 10)
        .background(hovered && !overDelete ? Color.leaf.opacity(0.06) : .clear,
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(alignment: .bottom) { if !last { Rule().padding(.horizontal, 18) } }
        .onHover { hovered = $0 }
    }

    /// The strip includes every turn, even for speakers beyond the first three.
    private func miniature(_ record: Record, people: [String]) -> some View {
        VStack(spacing: 9) {
            if people.isEmpty {
                Image(systemName: entry.hasAudio ? "waveform" : "text.alignleft").font(.system(size: 20)).foregroundStyle(Color.secondaryInk)
            } else {
                HStack(spacing: -7) {
                    ForEach(people.prefix(3), id: \.self) { uid in
                        Sparrow(color: .speaker(uid, scarf: true), size: layout.narrow ? 32 : 39, happy: hovered && !overDelete,
                                facingLeft: uid == people.prefix(3).last && people.count > 1)
                    }
                }
            }
            SpeechStrip(rows: record.meeting.rows, length: record.length, height: 5)
        }.frame(width: layout.narrow ? 88 : 126).accessibilityHidden(true)
    }

    private func summary(_ record: Record, people: [String]) -> some View {
        let preview = record.meeting.excerpt(for: words)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text(highlighted(record.title, matchingAny: words))
                    .font(.display(layout.narrow ? 16 : 18, weight: .semibold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.86)
                Spacer(minLength: 0)
                Label(timestamp(record.length), systemImage: entry.hasAudio ? "waveform" : "clock")
                    .font(.display(12, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(entry.hasAudio ? Color.leaf : Color.secondaryInk).fixedSize()
                    .help(entry.hasAudio ? L("녹음 있음", "Has a recording") : L("전문만 저장됨", "Transcript only"))
                    .accessibilityLabel((entry.hasAudio ? L("녹음 있음", "Recording available") : L("전문만 저장됨", "Transcript only")) + " " + timestamp(record.length))
            }
            Text(highlighted(people.isEmpty ? L("확인된 화자 없음", "No identified speakers") : people.joined(separator: "  ·  "), matchingAny: words))
                .font(.system(size: 13, weight: .medium)).lineLimit(1).foregroundStyle(Color.secondaryInk)
            if !preview.isEmpty {
                Text(highlighted(preview, matchingAny: words))
                    .font(.system(size: layout.narrow ? 14 : 15)).lineLimit(1)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
