import SwiftUI
import SafariServices

@MainActor final class VitaSession: ObservableObject {
    @Published private(set) var name = ""
    @Published private(set) var members: [StrideMember] = []
    private let directory = StrideDirectory()
    var owner: Bool { name == StrideDirectory.owner }
    var initial: Bool { owner && directory.initialPassword }
    func signIn(_ account: String, _ password: String) -> Bool {
        guard let user = directory.login(account, password) else { return false }
        name = user
        members = owner ? directory.members : []
        return true
    }
    func signOut() { name = ""; members = [] }
    func add(_ user: String, password: String) -> Bool {
        guard directory.add(as: name, name: user, password: password) else { return false }
        members = directory.members
        return true
    }
    func toggle(_ user: String) {
        if directory.toggle(as: name, name: user) { members = directory.members }
    }
    func change(_ old: String, _ new: String) -> Bool {
        guard directory.change(name: name, old: old, new: new) else { return false }
        if owner { members = directory.members }
        return true
    }
}

struct VitaLoginView: View {
    @EnvironmentObject private var session: VitaSession
    @State private var account = "admin"
    @State private var password = ""
    @State private var error = false
    @FocusState private var typing: Bool
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color.ritualGreen.opacity(0.17), Color(uiColor: .systemBackground)],
                           startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 26) {
                    Image(systemName: "leaf.circle.fill").font(.system(size: 72)).foregroundStyle(Color.ritualGreen)
                    VStack(spacing: 6) {
                        Text("VitaDay").font(.system(size: 38, weight: .bold, design: .rounded))
                        Text("登入這台裝置的帳號").foregroundStyle(.secondary)
                    }
                    RitualCard {
                        VStack(spacing: 18) {
                            HStack {
                                Image(systemName: "person").foregroundStyle(.secondary)
                                TextField("帳號", text: $account).textContentType(.username)
                                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                                    .submitLabel(.next).onSubmit { typing = true }
                            }
                            Divider()
                            HStack {
                                Image(systemName: "lock").foregroundStyle(.secondary)
                                SecureField("密碼", text: $password).textContentType(.password)
                                    .focused($typing).submitLabel(.go).onSubmit { submit() }
                            }
                            if error { Text("帳號或密碼錯誤，或帳號已停用。").font(.footnote).foregroundStyle(.red) }
                            Button(action: submit) {
                                Text("登入").fontWeight(.semibold).frame(maxWidth: .infinity).padding(.vertical, 7)
                            }.buttonStyle(.borderedProminent).disabled(account.isEmpty || password.isEmpty)
                        }
                    }
                    Text("家人帳號由管理者在「我的 → 帳號與權限」新增。")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }.padding(.horizontal, 24).padding(.top, 70).frame(maxWidth: 460).frame(maxWidth: .infinity)
            }.scrollDismissesKeyboard(.interactively)
        }
    }
    private func submit() {
        guard !password.isEmpty else { return }
        error = !session.signIn(account, password)
        password = ""
    }
}

struct VitaAccountsView: View {
    @EnvironmentObject private var session: VitaSession
    @State private var name = ""
    @State private var pass = ""
    @State private var old = ""
    @State private var next = ""
    @State private var confirm = ""
    @State private var result = ""
    var body: some View {
        Form {
            Section {
                LabeledContent(session.owner ? "管理者" : "家人", value: session.name)
                if session.initial { Text("目前使用初始密碼，建議先更改。").foregroundStyle(.orange) }
                Button("登出並切換帳號", role: .destructive) { session.signOut() }
            }
            if session.owner {
                Section {
                    ForEach(session.members) { user in
                        HStack {
                            Text(user.name)
                            Spacer()
                            Button(user.enabled ? "停用" : "重新啟用") { session.toggle(user.name) }.buttonStyle(.borderless)
                        }
                    }
                    TextField("家人帳號", text: $name).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("初始密碼，至少 8 碼", text: $pass)
                    Button("新增家人") {
                        if session.add(name, password: pass) {
                            result = "已新增家人，現在可在影片跟練指派課程。"
                            name = ""; pass = ""
                        } else { result = "帳號不可重複、含空白或超過 32 字，密碼至少 8 碼。" }
                    }.disabled(name.isEmpty || pass.count < 8)
                } header: { Text("家人帳號") } footer: {
                    Text("家人可在這台裝置看公開給全家或指定給自己的課程，並各自打卡。停用會保留紀錄。")
                }
            }
            Section("變更我的密碼") {
                SecureField("目前密碼", text: $old)
                SecureField("新密碼，至少 8 碼", text: $next)
                SecureField("確認新密碼", text: $confirm)
                Button("更新密碼") {
                    guard next == confirm else { result = "兩次新密碼不同。"; return }
                    if session.change(old, next) {
                        old = ""; next = ""; confirm = ""; result = "已更新密碼。"
                    } else { result = "請確認目前密碼正確，並使用不同的新密碼。" }
                }.disabled(old.isEmpty || next.count < 8 || confirm.isEmpty)
            }
        }.navigationTitle("帳號與權限").navigationBarTitleDisplayMode(.inline)
        .alert("帳號與權限", isPresented: Binding(get: { !result.isEmpty }, set: { if !$0 { result = "" } })) {
            Button("確定") { result = "" }
        } message: { Text(result) }
    }
}
struct StrideDestination: Identifiable {
    let id = UUID()
    let url: URL
}

struct StrideBrowser: UIViewControllerRepresentable {
    let url: URL
    let onFinish: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url: url)
        controller.delegate = context.coordinator
        controller.dismissButtonStyle = .close
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}

    final class Coordinator: NSObject, SFSafariViewControllerDelegate {
        let onFinish: () -> Void
        init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }
        func safariViewControllerDidFinish(_ controller: SFSafariViewController) { onFinish() }
    }
}
