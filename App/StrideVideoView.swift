import SwiftUI
import UniformTypeIdentifiers

struct StrideVideoView: View {
    @EnvironmentObject private var session: VitaSession
    @AppStorage("Stride.lessons.v1") private var data = Data()
    @State private var sharing = false
    @State private var receiving = false
    @State private var document = ExportFile()
    @State private var notice = ""
    private var editor: Bool { session.owner }
    @State private var editing: StrideLesson?
    @State private var removing: StrideLesson?
    @State private var destination: StrideDestination?
    @State private var tab = 0

    private var lessons: [StrideLesson] { allLessons.filter { $0.visible(to: session.name) } }
    private var allLessons: [StrideLesson] {
        let records = (try? JSONDecoder().decode([StrideLesson].self, from: data)) ?? []
        return records.sorted { $0.date < $1.date }
    }
    private func save(_ list: [StrideLesson]) {
        if let encoded = try? JSONEncoder().encode(list) { data = encoded }
    }
    private func replace(_ item: StrideLesson) {
        save(allLessons.filter { $0.id != item.id } + [item])
    }
    var body: some View {
        List {
            Section {
                NavigationLink { VitaAccountsView() } label: {
                    LabeledContent(editor ? "管理者" : "家人", value: session.name)
                }
                if editor {
                    Button("新增 YouTube 課程", systemImage: "plus.circle.fill") { editing = StrideLesson() }
                } else {
                    Button("登出並切換帳號") { session.signOut() }
                }
            }
            Section {
                let count = lessons.filter { $0.completed(by: session.name) != nil }.count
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
                let filtered = lessons.filter { tab == 2 || ($0.completed(by: session.name) == nil ? 0 : 1) == tab }
                if filtered.isEmpty {
                    Text(lessons.isEmpty ? "還沒有本機課程。管理者登入後即可貼上 YouTube 連結，安排第一堂課。" : "此分類尚無課程。")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(filtered) { lesson in row(lesson) }
            }
            if editor {
                Section {
                    Button("匯出課表", systemImage: "square.and.arrow.up") {
                        var items = allLessons
                        for i in items.indices {
                            items[i].checkedAt = nil
                            items[i].marks = nil
                            items[i].target = nil
                        }
                        guard let bytes = try? JSONEncoder().encode(items) else { return }
                        document = ExportFile(data: bytes)
                        sharing = true
                    }.disabled(lessons.isEmpty)
                    Button("匯入課表", systemImage: "square.and.arrow.down") { receiving = true }
                } header: { Text("分享課表") } footer: {
                    Text("匯出包含所有影片連結，移除指派與打卡。另一台手機的管理者可匯入，課程預設全家可見。")
                }
            }
        }
        .fileExporter(isPresented: $sharing, document: document, contentType: .json, defaultFilename: "VitaDay-Courses") { result in
            if case .failure(let error) = result { notice = error.localizedDescription }
        }
        .fileImporter(isPresented: $receiving, allowedContentTypes: [.json]) { result in
            guard editor else { return }
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let incoming = try JSONDecoder().decode([StrideLesson].self, from: Data(contentsOf: url))
                var list = allLessons
                var seen = Set(list.map(\.id))
                for var lesson in incoming {
                    guard seen.insert(lesson.id).inserted, let id = StrideYouTube.videoID(lesson.url),
                          !lesson.title.isEmpty, (1...300).contains(lesson.minutes) else { continue }
                    lesson.url = "https://www.youtube.com/watch?v=" + id
                    lesson.target = nil
                    lesson.marks = nil
                    lesson.checkedAt = nil
                    list.append(lesson)
                }
                notice = "新增 \(list.count - allLessons.count) 堂課，已略過重複或無效的課程。"
                save(list)
                tab = 2
            } catch { notice = "請選擇 VitaDay 匯出的課表檔案。" }
        }
        .alert("課表", isPresented: Binding(get: { !notice.isEmpty }, set: { if !$0 { notice = "" } })) {
            Button("確定") { notice = "" }
        } message: { Text(notice) }
        .navigationTitle("影片跟練")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { lesson in
            StrideLessonForm(lesson: lesson, isNew: !allLessons.contains { $0.id == lesson.id }) { item, count in
                guard editor else { return }
                save(allLessons.filter { $0.id != item.id } + item.weekly(count))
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
            if editor {
                Text("對象 · " + (item.target ?? "全家")).font(.caption).foregroundStyle(.secondary)
                if let names = item.marks?.keys.sorted(), !names.isEmpty {
                    Text("家人已完成 · " + names.joined(separator: "、")).font(.caption).foregroundStyle(Color.ritualGreen)
                }
            }
            if let done = item.completed(by: session.name) {
                Label("已於 \(Plan.displayDate(done)) 打卡", systemImage: "checkmark.circle.fill")
                    .font(.caption).foregroundStyle(Color.ritualGreen)
            }
            HStack {
                Button("播放", systemImage: "play.fill") {
                    if let url = URL(string: item.url) { destination = StrideDestination(url: url) }
                }
                Spacer()
                if item.target == nil || item.target == session.name {
                    let done = item.completed(by: session.name) != nil
                    Button(done ? "取消打卡" : "完成打卡") {
                        var updated = item
                        updated.check(session.name)
                        replace(updated)
                    }.disabled(!done && Plan.key(item.date) > Plan.key(Date()))
                }
                if editor {
                    Menu {
                        Button("編輯課程") { editing = item }
                        Button("移除課程", role: .destructive) { removing = item }
                    } label: { Image(systemName: "ellipsis.circle").accessibilityLabel("課程管理") }
                }
            }.buttonStyle(.borderless)
        }.padding(.vertical, 6)
    }

}
private struct StrideLessonForm: View {
    @Environment(\.dismiss) private var dismiss
    @State var lesson: StrideLesson
    @EnvironmentObject private var session: VitaSession
    let isNew: Bool
    @State private var weeks = 1
    let onSave: (StrideLesson, Int) -> Void
    private var videoID: String? { StrideYouTube.videoID(lesson.url) }
    var body: some View {
        NavigationStack {
            Form {
                Section("課程資料") {
                    TextField("課程名稱", text: $lesson.title)
                    TextField("系列名稱（選填）", text: $lesson.series)
                    DatePicker("日期", selection: $lesson.date, displayedComponents: .date)
                    Picker("開放對象", selection: $lesson.target) {
                        Text("全家").tag(nil as String?)
                        Text("只有管理者").tag(Optional("admin"))
                        ForEach(session.members) { user in
                            Text(user.name + (user.enabled ? "" : "（停用）")).tag(Optional(user.name))
                        }
                    }
                    if isNew { Stepper("每週一次，共 \(weeks) 週", value: $weeks, in: 1...52) }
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
                        onSave(lesson, weeks)
                        dismiss()
                    }.disabled(videoID == nil || lesson.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
