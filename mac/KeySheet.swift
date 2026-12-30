import AppKit
import SwiftUI

/// Saves or restores the meeting key with a password.
struct KeySheet: View {
    enum Mode: String, Identifiable { case backup, restore; var id: String { rawValue } }
    @ObservedObject var session: Session
    let mode: Mode
    @Environment(\.dismiss) private var dismiss
    @ViewState private var password = ""
    @ViewState private var again = ""
    @ViewState private var working = false
    @ViewState private var done = false
    @ViewState private var problem = ""
    private enum Field { case password, again }
    @FocusState private var focus: Field?

    private var ready: Bool {
        mode == .restore ? !password.isEmpty : password.count >= KeyBackup.shortest && password == again
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                SymbolTile(symbol: "key.fill", tint: .speaker("s3"), size: 40)
                Text(mode == .backup ? L("암호 키 백업", "Back Up the Key") : L("암호 키 복원", "Restore the Key"))
                    .font(.display(21)).accessibilityAddTraits(.isHeader)
            }
            Text(mode == .backup
                 ? L("백업 파일을 열 암호를 정하세요. 암호를 잊으면 백업도 쓸 수 없습니다.", "Choose a password for the backup file. The backup is useless without it.")
                 : L("백업할 때 정한 암호를 입력하고 파일을 선택하세요.", "Enter the password you chose for the backup, then select the file."))
                .lineSpacing(3).foregroundStyle(Color.secondaryInk).fixedSize(horizontal: false, vertical: true)
            if done {
                Label(mode == .backup ? L("백업했습니다. 이 Mac이 아닌 곳에 보관하세요.", "Backed up. Keep the file somewhere other than this Mac.")
                      : L("키를 복원했습니다.", "The key is restored."), systemImage: "checkmark.circle.fill")
                    .fontWeight(.medium).foregroundStyle(Color.leaf)
            } else {
                let label = mode == .backup ? L("암호 (\(KeyBackup.shortest)자 이상)", "Password (\(KeyBackup.shortest) or more characters)") : L("암호", "Password")
                SecureField(label, text: $password)
                    .accessibilityLabel(label).focused($focus, equals: .password)
                    .padding(.horizontal, 13).frame(height: 42).modifier(EntryField(focused: focus == .password))
                if mode == .backup {
                    SecureField(L("암호 다시 입력", "Repeat password"), text: $again)
                        .accessibilityLabel(L("암호 다시 입력", "Repeat password")).focused($focus, equals: .again)
                        .padding(.horizontal, 13).frame(height: 42).modifier(EntryField(focused: focus == .again))
                    if !again.isEmpty && again != password { AlertLine(text: L("암호가 서로 다릅니다.", "The passwords don’t match.")) }
                }
            }
            if !problem.isEmpty { AlertLine(text: problem) }
            HStack {
                if working { ProgressView().controlSize(.small) }
                Spacer()
                Button(done ? L("닫기", "Close") : L("취소", "Cancel")) { dismiss() }.buttonStyle(Outline()).keyboardShortcut(.cancelAction)
                if !done {
                    Button(mode == .backup ? L("파일로 저장", "Save File") : L("파일 선택", "Choose File"), action: run)
                        .buttonStyle(Action(compact: true)).keyboardShortcut(.defaultAction).disabled(!ready || working)
                }
            }
        }
        .textFieldStyle(.plain).modifier(SheetSurface(width: 440, tint: .speaker("s3")))
        .onAppear { focus = .password }
    }

    private func run() {
        problem = ""
        if mode == .backup {
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "Sparrow Hopping key.sparrowkey"
            guard panel.runModal() == .OK, let url = panel.url else { return }
            working = true
            session.backUpKey(password: password, to: url, finish)
        } else {
            let panel = NSOpenPanel()
            guard panel.runModal() == .OK, let url = panel.url else { return }
            guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 10_000, let data = try? Data(contentsOf: url) else {
                return finish(.format)
            }
            working = true
            session.restoreKey(data, password: password, finish)
        }
    }

    private func finish(_ result: Session.KeyResult) {
        working = false
        switch result {
        case .done: done = true
        case .password: problem = L("암호가 맞지 않습니다.", "The password is not correct.")
        case .format: problem = L("Sparrow Hopping 키 백업 파일이 아닙니다.", "This is not a Sparrow Hopping key backup.")
        case .wrongKey: problem = L("이 키로 열 수 있는 회의록이 없습니다.", "This key does not open any of your meetings.")
        case .inUse: problem = L("지금 키로 열리는 회의록이 있어 바꾸지 않았습니다.", "The current key still opens your meetings, so it was not replaced.")
        case .failed: problem = L("완료하지 못했습니다. 키체인 접근과 저장 공간을 확인해 주세요.", "Couldn’t finish. Check keychain access and free space.")
        }
    }
}
