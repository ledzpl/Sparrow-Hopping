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
    var first = true
    var last = true
    var play: (() -> Void)?
    var rename: (() -> Void)?
    var correct: (() -> Void)?
    @ViewState private var hovered = false
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var distinguish

    private var tint: Color { row.speaker == "unknown" ? .secondaryInk : .speaker(row.speaker) }
    private var active: Bool { heard || marked }
    private var time: String { timestamp(row.start) }

    @Environment(\.windowLayout) private var layout
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.onScreen) private var onScreen

    private var stacked: Bool { layout.narrow || size == .extraLarge }
    private var inset: CGFloat { layout.narrow ? 12 : 18 }
    private var vertical: CGFloat { layout.short ? 8 : 11 }
    private var timeWidth: CGFloat { play == nil ? 88 : 104 }
    private var nameWidth: CGFloat { size.rawValue >= 20 ? 135 : 118 }

    var body: some View {
        Group {
            if stacked {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 10) {
                        nameLink
                        timeLink
                        Spacer(minLength: 0)
                        controls
                    }
                    words.padding(.leading, 27)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    timeLink.frame(width: timeWidth, alignment: .leading)
                    nameLink.frame(width: nameWidth, alignment: .leading)
                    words.padding(.leading, 9)
                    controls
                }
            }
        }
        .padding(.horizontal, inset).padding(.vertical, vertical)
        .frame(minHeight: layout.short ? 46 : 54)
        .background(alignment: .topLeading) {
            focus
            if !first || !last {
                // The marker and connector stay together when the timestamp
                // moves above the words in a narrow window or at large type sizes.
                Rectangle().fill(contrast == .increased ? Color.secondaryInk : Color.subtle)
                    .frame(width: 1, height: last ? vertical + 16 : nil)
                    .padding(.top, first ? vertical + 16 : 0)
                    .padding(.leading, inset + (stacked ? 0 : timeWidth) + 9.5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .contentShape(Rectangle()).onHover { hovered = $0 }
        .animation(still || !onScreen ? nil : .easeOut(duration: 0.14), value: related)
        .animation(still || !onScreen ? nil : .easeOut(duration: 0.14), value: active)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var focus: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        if active || related {
            shape.fill(LinearGradient(colors: [tint.opacity(active ? 0.10 : 0.065), tint.opacity(active ? 0.055 : 0.025)],
                                      startPoint: .leading, endPoint: .trailing))
                .overlay(shape.strokeBorder(tint.opacity(contrast == .increased ? 1 : active ? 0.15 : 0)))
        } else if hovered {
            shape.fill(Color.ink.opacity(0.038))
        }
    }

    private var words: some View {
        Text(highlighted(row.text, matching: query))
            .font(.system(size: CGFloat(size.rawValue))).tracking(-0.06).lineSpacing(6)
            .foregroundStyle(row.pending && !active ? Color.secondaryInk : Color.ink)
            .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var controls: some View {
        if row.overlap || row.pending {
            HStack(spacing: 5) {
                if row.overlap {
                    Sign(kind: .overlap)
                        .help(L("겹침: 여러 사람이 동시에 말해 내용이나 화자가 부정확할 수 있습니다.", "Overlap: several people spoke at once, so the words or speaker may be wrong."))
                }
                if row.pending {
                    Sign(kind: .draft)
                        .help(L("잠정: 분석 중이라 바뀔 수 있습니다.", "Draft: still being analyzed and may change."))
                }
            }.padding(.leading, 10)
        }
        if let correct {
            Button(action: correct) {
                Image(systemName: "pencil").font(.system(size: 14, weight: .medium))
                    .frame(width: 32, height: 32).contentShape(Rectangle())
                    .background(hovered ? Color.leaf.opacity(0.09) : .clear, in: Circle())
            }
            .buttonStyle(.plain).foregroundStyle(hovered ? Color.leaf : Color.secondaryInk)
            .padding(.leading, 6)
            .opacity(hovered || contrast == .increased ? 1 : 0.75)
            .help(L("이 발언 수정", "Edit this remark"))
            .accessibilityLabel(L("\(name) 발언 수정", "Edit remark by \(name)"))
        }
    }

    @ViewBuilder private var timeLink: some View {
        if let play {
            Button(action: play) {
                HStack(spacing: 6) {
                    Image(systemName: heard ? "waveform" : "play.fill")
                        .font(.system(size: heard ? 12 : 9, weight: .semibold)).frame(width: 20, height: 20)
                        .background(hovered || heard ? Color.leaf.opacity(0.13) : Color.ink.opacity(0.045), in: Circle())
                    stamp
                }
                .foregroundStyle(hovered || heard ? Color.leaf : Color.secondaryInk)
                .frame(height: 28).contentShape(Rectangle())
            }.buttonStyle(.plain).help(L("여기부터 재생", "Play from here"))
                .accessibilityLabel(L("\(time)부터 재생", "Play from \(time)"))
        } else {
            stamp.foregroundStyle(active ? tint : Color.secondaryInk)
        }
    }

    private var stamp: some View {
        Text(highlighted(time, matching: query))
            .font(.display(12, weight: active ? .semibold : .medium)).monospacedDigit().fixedSize()
    }

    @ViewBuilder private var nameLink: some View {
        if let rename, row.speaker != "unknown" {
            Button(action: rename) { speakerLabel }
                .buttonStyle(.plain)
                .accessibilityLabel(name).accessibilityHint(L("화자 이름 변경", "Rename speaker"))
                .help(L("\(name) 이름 변경", "Rename \(name)"))
        } else {
            speakerLabel.accessibilityLabel(name).help(name)
        }
    }

    private var speakerLabel: some View {
        HStack(spacing: 7) {
            ZStack {
                Circle().fill(Color.canvas).frame(width: 16, height: 16)
                if distinguish, let number {
                    Circle().fill(tint)
                    Text("\(number)").font(.display(10)).monospacedDigit().foregroundStyle(Color.canvas)
                } else if active {
                    Circle().fill(tint)
                    Image(systemName: heard || row.pending ? "waveform" : "arrow.right")
                        .font(.system(size: 10, weight: .bold)).foregroundStyle(Color.canvas)
                } else {
                    Circle().fill(Color.speaker(row.speaker, scarf: true))
                        .frame(width: continues ? 6 : 9, height: continues ? 6 : 9)
                }
            }
            .frame(width: 20, height: 20).accessibilityHidden(true)
            Text(highlighted(name, matching: query))
                .font(.system(size: size.rawValue >= 20 ? 16 : 14, weight: .semibold))
                .lineLimit(1).truncationMode(.tail).foregroundStyle(tint)
        }
        .frame(height: 28).contentShape(Rectangle())
    }
}
