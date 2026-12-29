import SwiftUI

/// Every meeting kept on this Mac, newest first.
struct LibraryView: View {
    @ObservedObject var session: Session
    @ViewState private var deleting: Library.Entry?
    @ViewState private var query = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Text(L("회의록", "Meetings")).font(.system(size: 19, weight: .bold)).accessibilityAddTraits(.isHeader)
                LocalOnly().padding(.leading, 10)
                Spacer()
                Button(L("완료", "Done")) { session.closeLibrary() }.buttonStyle(Tool()).keyboardShortcut(.cancelAction)
            }.padding(.leading, 84).padding(.trailing, 14).frame(height: 52)
            if !session.error.isEmpty { AlertLine(text: session.error).padding(.bottom, 12) }
            if session.entries.isEmpty {
                empty
            } else {
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Color.secondaryInk).accessibilityHidden(true)
                        TextField(L("날짜, 이름, 발언 검색", "Search dates, names and words"), text: $query).textFieldStyle(.plain)
                        if !query.isEmpty {
                            Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.secondaryInk) }
                                .buttonStyle(.plain).accessibilityLabel(L("검색어 지우기", "Clear search"))
                        }
                    }.font(.system(size: 14)).padding(.horizontal, 13).frame(height: 38)
                        .background(Color.raised, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .frame(maxWidth: 732).padding(.horizontal, 46).padding(.top, 20).padding(.bottom, 6)
                    list
                }.modifier(Sheet())
            }
        }
        .foregroundStyle(Color.ink).background(Sky())
        .alert(L("이 회의록을 삭제할까요?", "Delete this meeting?"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { entry in
            Button(L("취소", "Cancel"), role: .cancel) {}
            Button(L("삭제", "Delete"), role: .destructive) { session.delete(entry) }
        } message: { entry in
            Text((entry.record.map { $0.title + "\n" } ?? "") + L("전문과 녹음을 되돌릴 수 없게 삭제합니다.", "The transcript and recording can't be recovered."))
        }
    }

    private var found: [Library.Entry] {
        let words = query.split(separator: " ").map(String.init)
        guard !words.isEmpty else { return session.entries }
        return session.entries.filter { entry in
            guard let record = entry.record else { return false }
            let all = record.title + "\n" + record.meeting.plainText
            return words.allSatisfy { all.localizedStandardContains($0) }
        }
    }

    @ViewBuilder private var list: some View {
        let found = found
        if found.isEmpty {
            Text(L("검색 결과가 없습니다", "No results")).font(.system(size: 15)).foregroundStyle(Color.secondaryInk)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(found) { entry in
                        RecordRow(entry: entry, open: { session.open(entry) }, delete: { deleting = entry })
                    }
                }.frame(maxWidth: 760).padding(.horizontal, 32).padding(.bottom, 24).frame(maxWidth: .infinity)
            }
        }
    }

    var empty: some View {
        VStack(spacing: 10) {
            WaitingWire(names: []).frame(maxWidth: .infinity).frame(minHeight: 178, maxHeight: 290)
            if session.listing {
                ProgressView().controlSize(.small)
            } else if session.error.isEmpty {
                Text(L("아직 회의록이 없습니다", "No meetings yet")).font(.system(size: 26, weight: .bold))
                Text(L("회의를 마치면 전문과 녹음을 암호화해 여기에 보관합니다.", "When a meeting ends, its transcript and recording are encrypted and kept here."))
                    .font(.system(size: 15)).foregroundStyle(Color.secondaryInk)
            } else {
                Button(L("다시 시도", "Try Again")) { session.showLibrary() }.buttonStyle(Outline())
            }
            Spacer()
        }.background(alignment: .top) { SkyScene().padding(.top, -52) }
    }
}

struct RecordRow: View {
    let entry: Library.Entry
    let open: () -> Void
    let delete: () -> Void
    @ViewState private var hovered = false

    var body: some View {
        HStack(spacing: 16) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 5) {
                    if let record = entry.record {
                        Text(record.title).font(.system(size: 16, weight: .semibold))
                        Text(detail(record)).font(.system(size: 13)).foregroundStyle(Color.secondaryInk).lineLimit(1)
                        if let first = record.meeting.rows.first {
                            Text(first.text).font(.system(size: 13)).foregroundStyle(Color.ink).lineLimit(1)
                            Ribbon(rows: record.meeting.rows, length: max(record.length, 1), height: 6) { _ in }
                                .allowsHitTesting(false).padding(.top, 5)
                        }
                    } else {
                        Text(L("열 수 없는 회의록", "Meeting can't be opened")).font(.system(size: 16, weight: .semibold))
                        Text(L("파일이 손상되었거나 이 Mac의 암호 키로 만든 것이 아닙니다.", "The file is damaged or was made with a different key."))
                            .font(.system(size: 13)).foregroundStyle(Color.secondaryInk)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(entry.record == nil)
            HStack(spacing: -9) {
                ForEach((entry.record?.meeting.participants ?? []).prefix(4), id: \.self) { Sparrow(color: .speaker($0), size: 34) }
            }.frame(width: 112, alignment: .trailing).accessibilityHidden(true)
            // The place stays, so every ribbon has the same length.
            Image(systemName: "waveform").foregroundStyle(Color.secondaryInk).opacity(entry.hasAudio ? 1 : 0)
                .help(entry.hasAudio ? L("녹음 있음", "Has a recording") : "")
                .accessibilityLabel(L("녹음 있음", "Has a recording")).accessibilityHidden(!entry.hasAudio)
            Button(action: delete) {
                Image(systemName: "trash").foregroundStyle(hovered ? Color.stopRed : Color.secondaryInk).frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).help(L("회의록 삭제", "Delete meeting"))
                .accessibilityLabel(L("삭제", "Delete") + (entry.record.map { " " + $0.title } ?? ""))
        }
        .padding(.horizontal, 14).padding(.vertical, 13)
        .background(Color.ink.opacity(hovered ? 0.045 : 0), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(alignment: .bottom) { Rectangle().fill(Color.subtle.opacity(0.7)).frame(height: 1).padding(.horizontal, 14) }
        .onHover { hovered = $0 }
    }

    private func detail(_ record: Record) -> String {
        let people = record.meeting.participants.map { record.meeting.name($0) }
        let names = people.isEmpty ? L("인식된 발언 없음", "No speech recognized") : people.joined(separator: ", ")
        return timestamp(record.length) + "   " + names
    }
}
