#if !VITADAY_HEALTHKIT
import SwiftUI

struct HealthWaterShortcutLink: View {
    var body: some View {
        NavigationLink {
            HealthWaterShortcutSettings()
        } label: {
            Label("用捷徑同步 Apple 健康", systemImage: "heart")
        }
    }
}

private struct HealthWaterShortcutSettings: View {
    @EnvironmentObject private var store: Store
    @State private var startDate = Date()
    private static let shortcutName = "VitaDay 水分同步"

    var body: some View {
        Form {
            Section {
                if let start = store.plan.hydration.healthShortcutSince {
                    LabeledContent("同步起始時間", value: "\(Plan.displayDate(start)) \(start.formatted(date: .omitted, time: .shortened))")
                    Link("執行同步捷徑", destination: Self.runShortcutURL)
                    Button("暫停提供飲水紀錄") {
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
            } footer: {
                Text("若之前已手動在健康裡登記，請選擇從最後一筆之後開始。捷徑只會收到毫升數和飲水時間。")
            }

            Section("在 iPhone 設定一次") {
                Text("1. 建立一個名為「\(Self.shortcutName)」的捷徑。")
                Text("2. 加入 VitaDay 的「取得待同步飲水紀錄」。")
                Text("3. 回到「加入動作」的搜尋欄，搜尋「重複」，選 Apple 內建的「重複每一個」（Repeat with Each）。將輸入設為上一步的結果。")
                Text("4. 把「記錄健康樣本」放在「重複每一個」和「結束重複」之間。選「水分」和 mL，數值用「重複項目 → 毫升數」，日期用「重複項目 → 飲水時間」。")
                Text("5. 在「記錄健康樣本」下方、「結束重複」上方，加入 VitaDay 的「標記飲水已同步」，把飲水紀錄設為「重複項目」。")
                Text("6. 解鎖 iPhone 後先手動執行一次，允許捷徑寫入健康的「水分」。")
                Link("建立捷徑", destination: URL(string: "shortcuts://create-shortcut")!)
            }

            Section("自動執行") {
                Text("可在「捷徑 → 自動化」設定離開 VitaDay 時立即執行。小工具打卡也會在下次執行時送出。同步需解鎖 iPhone。")
            }
        }
        .navigationTitle("Apple 健康水分")
    }

    private static var runShortcutURL: URL {
        var components = URLComponents()
        components.scheme = "shortcuts"
        components.host = "run-shortcut"
        components.queryItems = [URLQueryItem(name: "name", value: shortcutName)]
        return components.url!
    }
}
#endif
