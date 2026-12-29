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

/// Stays in the title bar through the whole meeting. Click for the full story.
struct LocalOnly: View {
    @ViewState private var open = false

    var body: some View {
        Button { open = true } label: {
            Label(L("오프라인 · 암호화", "Offline · Encrypted"), systemImage: "lock.fill")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.leaf).fixedSize()
                .padding(.horizontal, 9).frame(height: 24)
                .background(Color.leaf.opacity(0.1), in: Capsule(style: .circular)).contentShape(Capsule())
        }.buttonStyle(.plain).help(L("데이터를 어떻게 다루는지 보기", "See how your data is handled"))
            .popover(isPresented: $open, arrowEdge: .bottom) { PrivacyDetail() }
    }
}

struct PrivacyDetail: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(Promise.allCases, id: \.self) { PromiseRow(promise: $0) }
            Rectangle().fill(Color.subtle).frame(height: 1)
            Text(L("Wi-Fi를 끄고 회의를 시작해 직접 확인해 보세요. 내보낸 파일과 복사한 전문은 암호화되지 않습니다.",
                   "Turn off Wi-Fi and start a meeting to see for yourself. Exported files and copied text are not encrypted."))
                .font(.system(size: 12)).lineSpacing(3).foregroundStyle(Color.secondaryInk).fixedSize(horizontal: false, vertical: true)
        }.padding(22).frame(width: 330).foregroundStyle(Color.ink)
    }
}

struct PromiseRow: View {
    let promise: Promise
    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: promise.symbol).font(.system(size: 15, weight: .medium)).foregroundStyle(Color.leaf)
                .frame(width: 22, height: 17).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(promise.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ink)
                Text(promise.detail).font(.system(size: 12)).foregroundStyle(Color.secondaryInk)
            }.fixedSize(horizontal: false, vertical: true)
        }.accessibilityElement(children: .combine)
    }
}

/// What people should know before they press record.
struct LocalPromise: View {
    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            ForEach(Promise.allCases, id: \.self) { promise in
                PromiseRow(promise: promise).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
