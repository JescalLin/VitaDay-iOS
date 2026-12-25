import SwiftUI

struct COROSReport {
    let title: String
    let method: String
    var arguments: [String: Any] = [:]

    init(_ title: String, _ method: String, _ arguments: [String: Any] = [:]) {
        self.title = title
        self.method = method
        self.arguments = arguments
    }
}

private struct ReportLinks: View {
    let reports: [COROSReport]
    var body: some View {
        ForEach(reports, id: \.title) { report in
            NavigationLink(report.title) { COROSReportView(query: report) }
        }
    }
}

struct COROSReportsSection: View {
    let date: Date

    var body: some View {
        let day = Plan.key(date).replacingOccurrences(of: "-", with: "")
        let dates = ["startDate": day, "endDate": day]
        Section("當日明細 · \(Plan.displayDate(date))") {
            ReportLinks(reports: [
                COROSReport("睡眠 HRV 與逐筆數值", "querySleepHrv", dates),
                COROSReport("睡眠階段", "querySleepStages", dates),
                COROSReport("全天心率", "queryHeartRateTimeSeries", dates),
                COROSReport("全天壓力", "queryStressTimeSeries", dates),
                COROSReport("健康測量、呼吸與血氧", "queryHealthCheckTimeSeries", dates),
                COROSReport("每日活動與健康", "queryDailyHealthData", dates),
                COROSReport("EvoLab 歷史", "queryEvoLab", dates),
                COROSReport("訓練安排", "queryTrainingSchedule", dates)
            ])
        }
        Section {
            ReportLinks(reports: [
                COROSReport("近期健康測量或上次紀錄", "queryHealthCheckTimeSeries", ["days": 7]),
                COROSReport("跑步個人紀錄", "queryPersonalRecords", ["sport": "run"]),
                COROSReport("自行車個人紀錄", "queryPersonalRecords", ["sport": "cycle"]),
                COROSReport("跑步能力與賽事預測", "queryEvoLab"),
                COROSReport("訓練計畫庫", "queryTrainingPlanLibrary", ["statusList": [0,1,2]]),
                COROSReport("訓練課程庫", "queryWorkoutLibrary"),
                COROSReport("已儲存路線", "queryRoutes"),
                COROSReport("地圖標記", "queryMapMarkers"),
                COROSReport("裝置", "queryDevices"),
                COROSReport("個人資料", "queryUserInfo"),
                COROSReport("生理週期", "queryMenstruationCycles")
            ])
        } header: { Text("更多 COROS 資料") }
        footer: { Text("點開時連線讀取 COROS 原文，明細不寫入備份。支援項目依裝置與帳號而異。") }
    }
}

struct COROSActivityReports: View {
    let label: String
    let sport: Int

    var body: some View {
        let args: [String: Any] = ["labelId": label, "sportType": sport]
        List {
            ReportLinks(reports: [
                COROSReport("活動摘要", "queryActivitySummary", args),
                COROSReport("完整活動數據", "queryActivityDetail", args),
                COROSReport("分圈資料", "queryActivityLapData", args),
                COROSReport("最後 5 分鐘", "queryCustomActivityLapData", args.merging(["lastSeconds": 300]) { _, new in new }),
                COROSReport("活動標記", "queryActivityMarkers", ["labelId": label])
            ])
        }.navigationTitle("活動明細")
    }
}

private struct COROSReportView: View {
    let query: COROSReport
    @State private var lines: [String] = []
    @State private var error: String?
    @State private var loading = false
    @State private var cursor: String?
    @State private var selectedID = ""

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 7) {
                if !lines.isEmpty && (query.method == "queryTrainingPlanLibrary" || query.method == "queryWorkoutLibrary") {
                    let plan = query.method == "queryTrainingPlanLibrary"
                    TextField(plan ? "貼上 Plan ID" : "貼上 Workout ID", text: $selectedID)
                        .textFieldStyle(.roundedBorder)
                    let identifier = selectedID.trimmingCharacters(in: .whitespacesAndNewlines)
                    NavigationLink(plan ? "查看計畫內容" : "查看課程內容") {
                        COROSReportView(query: plan
                            ? COROSReport("計畫內容", "queryTrainingPlanDetails", ["planId": identifier])
                            : COROSReport("課程內容", "queryWorkoutDetails", ["workoutId": identifier]))
                    }.disabled(identifier.isEmpty)
                }
                ForEach(lines.indices, id: \.self) { index in
                    Text(verbatim: lines[index])
                        .font(.system(.footnote, design: .monospaced))
                        .textSelection(.enabled)
                }
                if loading {
                    ProgressView("讀取 COROS…")
                } else if let error {
                    Text(error)
                    Button("重試") { Task { await load() } }
                } else if cursor != nil {
                    Button("載入下一頁") { Task { await load() } }
                }
            }.padding().frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(query.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { if lines.isEmpty { await load() } }
    }

    @MainActor private func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        error = nil
        var page = query
        if let cursor { page.arguments["cursor"] = cursor }
        do {
            let text = try await COROSClient.report(page)
            let result = text.components(separatedBy: .newlines)
            lines.append(contentsOf: result)
            let prefix = "Next cursor:"
            cursor = result.first(where: { $0.hasPrefix(prefix) }).map {
                String($0.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct COROSCourseLink: View {
    let workout: COROSWorkout

    var body: some View {
        let parts = workout.id.split(separator: "-")
        if parts.count == 6 {
            let day = workout.date.replacingOccurrences(of: "-", with: "")
            let query = parts[4] == "standalone"
                ? COROSReport("課表明細", "queryScheduledWorkoutDetails", ["date": day, "idInPlan": String(parts[5])])
                : COROSReport("當日計畫", "queryTrainingPlanDetails", ["planId": String(parts[4]), "startDay": day, "endDay": day])
            NavigationLink("查看課表明細") { COROSReportView(query: query) }.font(.subheadline)
        }
    }
}
