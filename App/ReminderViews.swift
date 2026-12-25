import SwiftUI
import UIKit

struct ReminderSettingsView: View {
    @EnvironmentObject private var store: Store
    @ObservedObject var center: ReminderCenter
    @Environment(\.openURL) private var openURL
    @State private var requestingAccess = false
    @State private var testing = false

    var body: some View {
        Form {
            Section {
                switch center.status {
                case .some(.notDetermined):
                    Button("允許通知") {
                        requestingAccess = true
                        Task {
                            await center.requestAccess()
                            requestingAccess = false
                        }
                    }
                    .disabled(requestingAccess)
                case .some(.denied):
                    Label("通知權限已關閉", systemImage: "bell.slash")
                case .some(.authorized), .some(.provisional), .some(.ephemeral):
                    Label("已允許通知", systemImage: "bell.badge")
                    if !center.showsAlerts {
                        Text("通知可能只出現在通知中心。需要橫幅時，請在系統設定開啟。")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Button("發送測試通知") {
                        testing = true
                        Task {
                            await center.sendTest()
                            testing = false
                        }
                    }
                    .disabled(testing)
                case .some(_):
                    Label("通知目前無法使用", systemImage: "bell.slash")
                case .none:
                    ProgressView("正在讀取通知權限")
                }
                if center.status != nil && (center.status != .notDetermined || center.actionMessage != nil) {
                    Button("開啟系統通知設定", action: openNotificationSettings)
                }
                if let message = center.actionMessage {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
                if let error = center.scheduleError {
                    Text(error).font(.footnote).foregroundStyle(.secondary)
                    if center.canSchedule {
                        Button("重試排程") { center.sync(store.plan.reminderRequests) }
                    }
                }
            } footer: {
                if center.status == .denied {
                    Text("在 iPhone 設定開啟「允許通知」，回到 VitaDay 就會重新排程。")
                } else if center.status == .notDetermined {
                    Text("允許通知後，即可依下方設定在這台裝置上發送提醒。")
                }
            }

            Section {
                ReminderRow(title: "早餐", time: setting(\.breakfast))
                ReminderRow(title: "午餐", time: setting(\.lunch))
                ReminderRow(title: "晚餐", time: setting(\.dinner))
                ReminderRow(title: "睡前", time: setting(\.bedtime))
            } header: {
                Text("用藥提醒")
            } footer: {
                Text("開啟的時段每天提醒。")
            }

            Section("飲水提醒") {
                ForEach(Array(store.plan.reminders.water.enumerated()), id: \.element.id) { index, time in
                    ReminderRow(title: "飲水時段 \(index + 1)", time: waterTime(time))
                        .swipeActions {
                            Button("刪除", role: .destructive) {
                                store.update { $0.reminders.water.removeAll { $0.id == time.id } }
                            }
                        }
                }
                Button {
                    store.update {
                        guard $0.reminders.water.count < ReminderSettings.maxWaterTimes else { return }
                        let usedHours = Set($0.reminders.water.map(\.hour))
                        let hour = (7...22).first { !usedHours.contains($0) } ?? 10
                        $0.reminders.water.append(ReminderTime(hour: hour, enabled: true))
                    }
                } label: {
                    Label("新增飲水提醒", systemImage: "plus")
                }
                .disabled(store.plan.reminders.water.count >= ReminderSettings.maxWaterTimes)
            }

            Section {
                ReminderRow(title: "運動", time: setting(\.workout))
            } header: {
                Text("運動提醒")
            } footer: {
                Text("依「計畫」裡的每週運動排程提醒。休息日與空白日會跳過。")
            }
        }
        .vitaPage()
        .navigationTitle("提醒設定")
    }

    private func openNotificationSettings() {
        guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
        openURL(url) { accepted in
            if !accepted, let appSettings = URL(string: UIApplication.openSettingsURLString) {
                openURL(appSettings)
            }
        }
    }

    private func setting(_ keyPath: WritableKeyPath<ReminderSettings, ReminderTime>) -> Binding<ReminderTime> {
        Binding {
            store.plan.reminders[keyPath: keyPath]
        } set: { time in
            store.update { $0.reminders[keyPath: keyPath] = time }
        }
    }

    private func waterTime(_ time: ReminderTime) -> Binding<ReminderTime> {
        Binding {
            store.plan.reminders.water.first(where: { $0.id == time.id }) ?? time
        } set: { newValue in
            store.update { plan in
                guard let index = plan.reminders.water.firstIndex(where: { $0.id == time.id }) else { return }
                plan.reminders.water[index] = newValue
            }
        }
    }
}

private struct ReminderRow: View {
    let title: String
    @Binding var time: ReminderTime

    var body: some View {
        VStack(alignment: .leading) {
            Toggle(title, isOn: $time.enabled)
            DatePicker("提醒時間", selection: clock, displayedComponents: .hourAndMinute)
                .accessibilityLabel("\(title)提醒時間")
        }
    }

    private var clock: Binding<Date> {
        Binding {
            Calendar.current.date(from: DateComponents(hour: time.hour, minute: time.minute)) ?? Date()
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            var updated = time
            updated.hour = parts.hour ?? time.hour
            updated.minute = parts.minute ?? time.minute
            time = updated
        }
    }
}
