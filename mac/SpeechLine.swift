import SwiftUI

struct SpeechLine: View {
    let row: Speech
    let number: Int?
    let name: String
    let continues: Bool
    let marked: Bool
    var heard = false
    var size = ReadingSize.standard
    var query = ""
    var related = false
    let canEdit: Bool
    var play: (() -> Void)?
    let rename: () -> Void
    let correct: () -> Void
    @ViewState private var hovered = false
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var distinguish

    private var tint: Color { row.speaker == "unknown" ? .secondaryInk : .speaker(row.speaker) }
    private var active: Bool { heard || marked }
    private var time: String { timestamp(row.start) }

    @Environment(\.windowLayout) private var layout
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Group {
            if layout.narrow || size == .extraLarge {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 12) {
                        nameLink
                        timeLink
                        Spacer(minLength: 0)
                        controls
                    }
                    words
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 15) {
                    timeLink.frame(width: 90, alignment: .leading)
                    nameLink.frame(width: size.rawValue >= 20 ? 120 : 100, alignment: .leading)
                    words
                    controls
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, layout.short ? 7 : 11)
        .frame(minHeight: layout.short ? 46 : 55)
        .background {
            let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
            shape.fill(tint.opacity(active ? 0.105 : related ? 0.065 : hovered ? 0.04 : 0))
            if active || related {
                Capsule().fill(tint).frame(width: active ? 3 : 2)
                    .padding(.vertical, 13).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 3)
            } else if !hovered {
                Rule().opacity(contrast == .increased ? 1 : 0.66)
                    .padding(.leading, 14).padding(.trailing, 14).frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .contentShape(Rectangle()).onHover { hovered = $0 }
        .animation(still ? nil : .easeOut(duration: 0.14), value: related)
        .accessibilityElement(children: .contain)
    }

    private var words: some View {
        Text(highlighted(row.text, matching: query))
            .font(.system(size: CGFloat(size.rawValue))).tracking(-0.08).lineSpacing(6)
            .foregroundStyle(row.pending ? Color.secondaryInk : Color.ink)
            .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var controls: some View {
        if row.overlap || row.pending {
            HStack(spacing: 4) {
                if row.overlap {
                    Sign(kind: .overlap)
                        .help(L("겹침: 여러 사람이 동시에 말해 내용이나 화자가 부정확할 수 있습니다.", "Overlap: several people spoke at once, so the words or speaker may be wrong."))
                }
                if row.pending {
                    Sign(kind: .draft)
                        .help(L("잠정: 분석 중이라 바뀔 수 있습니다.", "Draft: still being analyzed and may change."))
                }
            }
        }
        if canEdit {
            Button(action: correct) {
                Image(systemName: "pencil").font(.system(size: 14, weight: .medium))
                    .frame(width: 32, height: 32).contentShape(Rectangle())
                    .background(hovered ? Color.leaf.opacity(0.09) : .clear, in: Circle())
            }
            .buttonStyle(.plain).foregroundStyle(hovered ? Color.leaf : Color.secondaryInk)
            .opacity(hovered || contrast == .increased ? 1 : 0.84)
            .help(L("이 발언 수정", "Edit this remark"))
            .accessibilityLabel(L("\(name) 발언 수정", "Edit remark by \(name)"))
        }
    }

    @ViewBuilder private var timeLink: some View {
        if let play {
            Button(action: play) {
                HStack(spacing: 6) {
                    Image(systemName: heard ? "waveform" : "play.fill")
                        .font(.system(size: 10, weight: .semibold)).frame(width: 18, height: 18)
                        .background(hovered || heard ? Color.leaf.opacity(0.13) : .clear, in: Circle())
                    stamp
                }
                .foregroundStyle(hovered || heard ? Color.leaf : Color.secondaryInk)
                .frame(height: 28).contentShape(Rectangle())
            }.buttonStyle(.plain).help(L("여기부터 재생", "Play from here"))
                .accessibilityLabel(L("\(time)부터 재생", "Play from \(time)"))
        } else {
            stamp.foregroundStyle(Color.secondaryInk)
        }
    }

    private var stamp: some View {
        Text(highlighted(time, matching: query)).font(.display(12, weight: .medium)).monospacedDigit().fixedSize()
    }

    @ViewBuilder private var nameLink: some View {
        if row.speaker == "unknown" {
            speakerLabel.accessibilityLabel(name).help(name)
        } else {
            Button(action: rename) { speakerLabel }
                .buttonStyle(.plain)
                .accessibilityLabel(name).accessibilityHint(L("화자 이름 변경", "Rename speaker"))
                .help(L("\(name) 이름 변경", "Rename \(name)"))
        }
    }

    private var speakerLabel: some View {
        HStack(spacing: 8) {
            if active {
                Image(systemName: heard ? "waveform" : "arrow.right")
                    .font(.system(size: 11, weight: .bold)).foregroundStyle(tint)
                    .frame(width: 11)
            } else if distinguish, let number {
                Text("\(number)").font(.display(11)).monospacedDigit().foregroundStyle(tint)
                    .frame(width: 19, height: 19).background(tint.opacity(0.12), in: Circle())
            } else {
                Circle().fill(Color.speaker(row.speaker, scarf: true)).frame(width: 8, height: 8)
                    .frame(width: 11).opacity(continues ? 0.45 : 1)
            }
            Text(highlighted(name, matching: query))
                .font(.system(size: size.rawValue >= 20 ? 16 : 14, weight: .semibold))
                .lineLimit(1).truncationMode(.tail).foregroundStyle(tint)
        }
        .frame(height: 28).contentShape(Rectangle())
    }
}
