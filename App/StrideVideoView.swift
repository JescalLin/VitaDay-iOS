import SwiftUI
import CommonCrypto

private struct StrideLesson: Codable, Identifiable {
    var id = UUID()
    var title = ""
    var series = ""
    var url = ""
    var date = Date()
    var minutes = 15
    var note = ""
    var checkedAt: Date?
}

// Only gates editing on this device. NAS permissions are always checked by the server.
private enum DeviceEditor {
    static let initial = "47f068cf20a94f31ae027d9b58e13b093996e5c98cad66c3:VMKXss6W8JvvHPOdsQb0H4oF5XaDtypKBgau4BHjmzA="
    static func verifier(_ value: String, salt: String) -> String? {
        guard !value.isEmpty, value.utf8.count <= 512 else { return nil }
        let bytes = Array(salt.utf8)
        var result = [UInt8](repeating: 0, count: 32)
        let status = value.withCString { pointer in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), pointer, value.utf8.count,
                                 bytes, bytes.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                                 600000, &result, 32)
        }
        guard status == kCCSuccess else { return nil }
        return salt + ":" + Data(result).base64EncodedString()
    }
}

struct StrideVideoView: View {
    @AppStorage("Stride.lessons.v1") private var data = Data()
    @AppStorage("Stride.editor.v1") private var credential = DeviceEditor.initial
    @AppStorage("VitaDay.STRIDE.origin.v1") private var server = ""
    @State private var editor = false
    @State private var username = "admin"
    @State private var pass = ""
    @State private var replacement = ""
    @State private var message = ""
    @State private var editing: StrideLesson?
    @State private var removing: StrideLesson?
    @State private var destination: StrideDestination?
    @State private var tab = 0

    private var lessons: [StrideLesson] {
        let records = (try? JSONDecoder().decode([StrideLesson].self, from: data)) ?? []
        return records.sorted { $0.date < $1.date }
    }
    private func save(_ list: [StrideLesson]) {
        if let encoded = try? JSONEncoder().encode(list) { data = encoded }
    }
    private func replace(_ item: StrideLesson) {
        save(lessons.filter { $0.id != item.id } + [item])
    }
    private func open(_ route: String) {
        if let url = URL(string: server + "/#" + route) { destination = StrideDestination(url: url) }
    }
    var body: some View {
        List {
            if !server.isEmpty {
                Section("家庭共享 · NAS") {
                    Button("家庭影片與打卡", systemImage: "person.2.fill") { open("video") }
                    Button("家庭課程後台", systemImage: "calendar.badge.plus") { open("admin") }
                }
            }
            Section {
                let count = lessons.filter { $0.checkedAt != nil }.count
                HStack {
                    Label("本機課程", systemImage: "play.rectangle.fill").font(.headline)
                    Spacer()
                    Text("\(count) / \(lessons.count) 堂完成").font(.caption).monospacedDigit()
                }
                ProgressView(value: Double(count), total: Double(max(1, lessons.count))).tint(.ritualGreen)
                Picker("篩選課程", selection: $tab) {
                    Text("待跟練").tag(0)
                    Text("已打卡").tag(1)
                    Text("全部").tag(2)
                }.pickerStyle(.segmented)
                let filtered = lessons.filter { tab == 2 || ($0.checkedAt == nil ? 0 : 1) == tab }
                if filtered.isEmpty {
                    Text(lessons.isEmpty ? "還沒有本機課程。管理者登入後即可貼上 YouTube 連結，安排第一堂課。" : "此分類尚無課程。")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(filtered) { lesson in row(lesson) }
            }
            controls
            Section {
                NavigationLink("設定家庭訓練室") { StrideTrainingView() }
            } footer: {
                Text("本機課程只保存在這台裝置。要讓家人各自打卡，請在家庭課程後台排課。兩邊的管理密碼分開設定。")
            }
        }
        .navigationTitle("影片跟練")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { lesson in
            StrideLessonForm(lesson: lesson) { item in
                guard editor else { return }
                replace(item)
                tab = 2
            }
        }
        .fullScreenCover(item: $destination) { d in
            StrideBrowser(url: d.url) { destination = nil }.ignoresSafeArea()
        }
        .confirmationDialog("移除這堂課與打卡紀錄？", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), titleVisibility: .visible, presenting: removing) { item in
            Button("移除課程", role: .destructive) {
                if editor { save(lessons.filter { $0.id != item.id }) }
            }
        }
    }

    private func row(_ item: StrideLesson) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(Plan.displayDate(item.date)).monospacedDigit()
                Spacer()
                Text("\(item.minutes) 分鐘")
            }.font(.caption.weight(.medium)).foregroundStyle(.secondary)
            if !item.series.isEmpty { Text(item.series).font(.caption).foregroundStyle(Color.ritualGreen) }
            Text(item.title).font(.headline)
            if !item.note.isEmpty { Text(item.note).font(.subheadline) }
            if let done = item.checkedAt {
                Label("已於 \(Plan.displayDate(done)) 打卡", systemImage: "checkmark.circle.fill")
                    .font(.caption).foregroundStyle(Color.ritualGreen)
            }
            HStack {
                Button("播放", systemImage: "play.fill") {
                    if let url = URL(string: item.url) { destination = StrideDestination(url: url) }
                }
                Spacer()
                Button(item.checkedAt == nil ? "完成打卡" : "取消打卡") {
                    var updated = item
                    updated.checkedAt = item.checkedAt == nil ? Date() : nil
                    replace(updated)
                }.disabled(item.checkedAt == nil && Plan.key(item.date) > Plan.key(Date()))
                if editor {
                    Menu {
                        Button("編輯課程") { editing = item }
                        Button("移除課程", role: .destructive) { removing = item }
                    } label: { Image(systemName: "ellipsis.circle").accessibilityLabel("課程管理") }
                }
            }.buttonStyle(.borderless)
        }.padding(.vertical, 6)
    }

    private var controls: some View {
        Section("本機管理者") {
            if editor {
                Button("新增 YouTube 課程", systemImage: "plus.circle.fill") { editing = StrideLesson() }
                DisclosureGroup("更改管理密碼") {
                    SecureField("新密碼，至少 10 字元", text: $replacement)
                    Button("儲存新密碼") {
                        if let next = DeviceEditor.verifier(replacement, salt: UUID().uuidString) {
                            credential = next
                            replacement = ""
                            message = "本機密碼已更新"
                        } else { message = "請確認密碼長度" }
                    }.disabled(replacement.count < 10)
                }
                Button("登出管理者") { editor = false; replacement = ""; message = "" }
            } else {
                TextField("帳號", text: $username).textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("管理密碼", text: $pass)
                Button("登入課程後台") {
                    defer { pass = "" }
                    let salt = String(credential.prefix { $0 != ":" })
                    if username == "admin", DeviceEditor.verifier(pass, salt: salt) == credential {
                        editor = true
                        message = credential == DeviceEditor.initial ? "使用初始密碼，建議登入後更改。" : ""
                    } else { message = "帳號或密碼不正確" }
                }.disabled(pass.isEmpty)
            }
            if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.secondary) }
        }
    }
}

private struct StrideLessonForm: View {
    @Environment(\.dismiss) private var dismiss
    @State var lesson: StrideLesson
    let onSave: (StrideLesson) -> Void
    private var videoID: String? { StrideYouTube.videoID(lesson.url) }
    var body: some View {
        NavigationStack {
            Form {
                Section("課程資料") {
                    TextField("課程名稱", text: $lesson.title)
                    TextField("系列名稱（選填）", text: $lesson.series)
                    DatePicker("日期", selection: $lesson.date, displayedComponents: .date)
                    Stepper("時長 \(lesson.minutes) 分鐘", value: $lesson.minutes, in: 1...300)
                    TextField("動作與注意事項", text: $lesson.note, axis: .vertical)
                }
                Section {
                    TextField("貼上 YouTube 影片連結", text: $lesson.url, axis: .vertical)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    if !lesson.url.isEmpty && videoID == nil { Text("請貼上有效的單支 YouTube 影片網址。").foregroundStyle(.orange) }
                } footer: {
                    Text("可使用不公開影片。持有網址的人都能觀看，私人影片需另有 YouTube 授權。")
                }
            }
            .navigationTitle("編排課程")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        guard let id = videoID else { return }
                        lesson.url = "https://www.youtube.com/watch?v=" + id
                        onSave(lesson)
                        dismiss()
                    }.disabled(videoID == nil || lesson.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
