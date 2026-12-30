import SwiftUI

/// Three facts that hold for everything in the app.
enum Promise: CaseIterable {
    case offline, local, encrypted

    var symbol: String {
        switch self {
        case .offline: return "wifi.slash"
        case .local: return "laptopcomputer"
        case .encrypted: return "lock.fill"
        }
    }

    var title: String {
        switch self {
        case .offline: return L("네트워크가 필요 없습니다", "No network needed")
        case .local: return L("이 Mac을 벗어나지 않습니다", "Never leaves this Mac")
        case .encrypted: return L("암호화해 저장합니다", "Encrypted when saved")
        }
    }

    var detail: String {
        switch self {
        case .offline: return L("인터넷을 꺼도 모두 작동합니다.", "Everything works with the internet off.")
        case .local: return L("녹음과 전문을 전송하지 않습니다.", "Audio and text are never sent.")
        case .encrypted: return L("전문, 녹음, 목소리에 AES-256을 씁니다.", "AES-256 for text, audio and voices.")
        }
    }
}

/// The privacy disclosure is part of preparation and stays available during the meeting.
struct LocalOnly: View {
    var expanded = false
    var iconOnly = false
    @Environment(\.windowLayout) private var layout
    @ViewState private var open = false
    @ViewState private var hovered = false
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        Button { open = true } label: {
            HStack(spacing: 6) {
                Image(systemName: expanded ? "lock.shield.fill" : "lock.fill")
                    .font(.system(size: expanded ? 14 : 11, weight: .semibold)).accessibilityHidden(true)
                if expanded {
                    Text(layout.narrow ? L("이 Mac에서만 처리 · 암호화 저장", "On this Mac only · Encrypted")
                         : L("이 Mac에서만 음성을 처리하고 회의록을 암호화해 저장합니다.", "Speech stays on this Mac. Meetings are encrypted."))
                    Image(systemName: "info.circle").accessibilityHidden(true)
                } else if !iconOnly {
                    Text(L("오프라인 · 암호화", "Offline · Encrypted"))
                }
            }
            .font(.system(size: expanded ? 13 : 12, weight: expanded ? .regular : .medium)).fixedSize()
            .foregroundStyle(expanded && !hovered ? Color.secondaryInk : Color.ink)
            .padding(.horizontal, 10).frame(height: expanded ? 32 : 26)
            .background(Color.panel.opacity(opaque ? 1 : expanded && !layout.narrow ? 0 : 0.70), in: Capsule())
            .background(Color.ink.opacity(hovered ? 0.11 : 0), in: Capsule())
            .contentShape(Capsule())
        }.buttonStyle(.plain).onHover { hovered = $0 }
            .accessibilityLabel(L("오프라인 처리와 암호화 저장 안내", "About offline processing and encrypted storage"))
            .help(L("데이터를 어떻게 다루는지 보기", "See how your data is handled"))
            .popover(isPresented: $open) { PrivacyDetail() }
    }
}

struct PrivacyDetail: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            ForEach(Promise.allCases, id: \.self) { PromiseRow(promise: $0) }
            Rule()
            Text(L("복사한 전문과 내보낸 파일은 암호화되지 않습니다. 공유할 때 주의하세요.",
                   "Exported files and copied text are unencrypted. Take care when sharing them."))
                .font(.system(size: 12)).lineSpacing(3).foregroundStyle(Color.secondaryInk).fixedSize(horizontal: false, vertical: true)
        }.padding(22).frame(width: 330).foregroundStyle(Color.ink).background(Color.panel)
    }
}

struct PromiseRow: View {
    let promise: Promise
    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            SymbolTile(symbol: promise.symbol, tint: promise == .offline ? .speaker("s1") :
                        promise == .local ? .speaker("s4") : .leaf, size: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(promise.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ink)
                Text(promise.detail).font(.system(size: 12)).lineSpacing(2).foregroundStyle(Color.secondaryInk)
            }.fixedSize(horizontal: false, vertical: true)
        }.accessibilityElement(children: .combine)
    }
}
