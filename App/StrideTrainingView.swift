import SwiftUI
import SafariServices

/// STRIDE runs on the household NAS. The app stores only the server origin.
struct StrideTrainingView: View {
    @AppStorage("VitaDay.STRIDE.origin.v1") private var origin = ""
    @State private var draft = ""
    @State private var destination: StrideDestination?
    @FocusState private var editing: Bool

    private var cleanAddress: String {
        draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var validated: String? {
        guard var parts = URLComponents(string: cleanAddress),
              let scheme = parts.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil,
              parts.path.isEmpty || parts.path == "/",
              parts.query == nil, parts.fragment == nil,
              (1...65535).contains(parts.port ?? 80) else { return nil }
        parts.path = ""
        return parts.url?.absoluteString
    }

    var body: some View {
        Form {
            Section {
                TextField("http://192.168.1.20:8787", text: $draft)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($editing)
                    .accessibilityLabel("STRIDE 伺服器網址")
                Button(origin.isEmpty ? "儲存並開啟訓練室" : "更新網址並開啟") {
                    guard let address = validated else { return }
                    origin = address
                    editing = false
                    launch("home", server: address)
                }
                .disabled(validated == nil)
                if !cleanAddress.isEmpty && validated == nil {
                    Text("請輸入含 http:// 或 https:// 的主機網址，不含路徑、帳密或參數。")
                        .foregroundStyle(.secondary).font(.footnote)
                }
            } header: {
                Text("家用 NAS")
            } footer: {
                Text("連上家中網路，輸入 STRIDE 網址並登入。家庭課程和打卡保存在 NAS，與本機課程分開。跑步月曆請從「紀錄」查看。")
            }

            if !origin.isEmpty {
                Section("我的訓練") {
                    entry("今日訓練", "figure.run", "home")
                    entry("跑力試算與備賽安排", "chart.bar.fill", "power")
                    entry("訓練課表", "list.bullet.rectangle", "videos")
                    entry("影片跟練", "play.rectangle.fill", "video")
                    entry("打卡紀錄", "checkmark.circle.fill", "done")
                }
                Section {
                    entry("連結 COROS 與 Garmin", "arrow.triangle.2.circlepath", "sync")
                    entry("課程後台", "video.badge.plus", "admin")
                    entry("家庭帳號與權限", "person.2.fill", "me")
                    Button("忘記伺服器網址", role: .destructive) {
                        origin = ""
                        draft = ""
                    }
                } footer: {
                    Text("目前連線至 \(origin)。若要切換使用者，請先在 STRIDE 的「我的」登出。忘記網址不會清除帳號或紀錄。")
                }
            }
        }
        .navigationTitle("STRIDE 訓練室")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if draft.isEmpty { draft = origin } }
        .fullScreenCover(item: $destination) { item in
            StrideBrowser(url: item.url) { destination = nil }
                .ignoresSafeArea()
        }
    }

    private func entry(_ title: String, _ symbol: String, _ route: String) -> some View {
        Button { launch(route, server: origin) } label: {
            Label(title, systemImage: symbol)
        }
    }

    private func launch(_ route: String, server: String) {
        guard var parts = URLComponents(string: server),
              let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme),
              parts.host != nil else { return }
        parts.path = "/"
        parts.fragment = route
        if let url = parts.url { destination = StrideDestination(url: url) }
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
