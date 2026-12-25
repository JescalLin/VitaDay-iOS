import SwiftUI

enum WaterShortcut {
    static let name = "VitaDay水分同步"
    static let file = Bundle.main.url(forResource: name, withExtension: "shortcut")

    static func url(named name: String) -> URL? {
        var components = URLComponents()
        components.scheme = "shortcuts"
        components.host = "run-shortcut"
        components.queryItems = [URLQueryItem(name: "name", value: name)]
        return components.url
    }
}

struct HealthWaterShortcutLink: View {
    @EnvironmentObject private var store: Store
    @AppStorage("waterShortcut.spacedName") private var spacedName = false

    var body: some View {
        if store.plan.hydration.healthShortcutSince != nil,
           let url = WaterShortcut.url(named: spacedName ? "VitaDay 水分同步" : WaterShortcut.name) {
            Link(destination: url) {
                Label("立即同步水分", systemImage: "arrow.triangle.2.circlepath")
            }
        }
        NavigationLink {
            HealthWaterShortcutSettings()
        } label: {
            Label("水分同步捷徑", systemImage: "drop.fill")
        }
    }
}

private struct HealthWaterShortcutSettings: View {
    @EnvironmentObject private var store: Store
    @State private var startDate = Date()
    @AppStorage("waterShortcut.spacedName") private var spacedName = false
    @Environment(\.scenePhase) private var phase

    private var selectedName: String { spacedName ? "VitaDay 水分同步" : WaterShortcut.name }

    var body: some View {
        Form {
            Section {
                if let start = store.plan.hydration.healthShortcutSince {
                    LabeledContent("同步起始時間", value: "\(Plan.displayDate(start)) \(start.formatted(date: .omitted, time: .shortened))")
                    LabeledContent("待同步", value: "\(shortcutWaterRecords(store.plan.hydration).count) 筆")
                    if let url = WaterShortcut.url(named: selectedName) {
                        Link(destination: url) {
                            Label("立即同步水分", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                    Button("暫停同步", role: .destructive) {
                        startDate = start
                        store.update { $0.hydration.healthShortcutSince = nil }
                    }
                } else {
                    DatePicker("同步起始時間", selection: $startDate, in: ...Date())
                        .environment(\.locale, Locale(identifier: "zh_TW"))
                    Button("允許捷徑取得飲水紀錄") {
                        store.update { $0.hydration.healthShortcutSince = startDate }
                    }
                }
            } header: {
                Text("Apple 健康")
            } footer: {
                Text("只提供起始時間後尚未同步的紀錄。若已手動登記，請選擇最後一筆之後的時間。第一次執行時，請允許寫入「水分」。")
            }

            Section {
                if let file = WaterShortcut.file {
                    ShareLink(item: file) {
                        Label("安裝內建捷徑", systemImage: "square.and.arrow.up")
                    }
                    Text("已安裝可直接使用。首次安裝請選「捷徑」，或先儲存到「檔案」，再點開檔案加入捷徑。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Picker("捷徑名稱", selection: $spacedName) {
                    Text(WaterShortcut.name).tag(false)
                    Text("VitaDay 水分同步").tag(true)
                }
                .pickerStyle(.inline)
            } header: {
                Text("捷徑設定")
            } footer: {
                Text("預設使用「VitaDay水分同步」。曾自行加上空格才需要選第二項。覆蓋更新後可繼續使用原本的捷徑。")
            }
            Section("自動執行（選用）") {
                Text("在「捷徑」的「自動化」選擇關閉 VitaDay 時立即執行「\(selectedName)」。小工具打卡會在下次執行時一起送出。")
            }
        }
        .vitaPage()
        .navigationTitle("水分同步捷徑")
        .onChange(of: phase) { _, value in
            if value == .active { _ = store.load() }
        }
    }
}
