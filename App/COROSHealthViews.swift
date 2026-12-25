import SwiftUI
import Charts

struct COROSHealthCard: View {
    @EnvironmentObject private var store: Store
    let date: Date

    var body: some View {
        let fields = store.plan.corosHealth.days[Plan.key(date)] ?? [:]
        let history = store.plan.corosHealth.days
        let hrv = (0..<7).reversed().map { offset -> Double? in
            guard let day = Calendar.current.date(byAdding: .day, value: -offset, to: date) else { return nil }
            return COROSHealth.number(history[Plan.key(day)]?["HRV Avg"])
        }
        return NavigationLink {
            COROSHealthView(date: date)
        } label: {
            RitualCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VitaGlyph(symbol: "waveform.path.ecg", tint: .vitaCoral)
                        Text("COROS 健康").font(.headline)
                        Spacer(minLength: 0)
                        if hrv.contains(where: { $0 != nil }) {
                            WeekBars(values: hrv, color: .vitaCoral)
                                .accessibilityLabel("近七日 HRV")
                        }
                        Image(systemName: "chevron.right").font(.caption)
                    }
                    if fields.isEmpty {
                        Text(store.corosConnected ? "這天尚無資料，查看趨勢與同步狀態" : "查看紀錄或連結 COROS")
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        WellnessMetricGroup {
                            WellnessMetric(label: "夜間 HRV", value: fields["HRV Avg"] ?? "—")
                            WellnessMetric(label: "靜息心率", value: fields["Test RHR"] ?? "—")
                            WellnessMetric(label: "恢復", value: fields["Recovery"] ?? "—")
                        }
                    }
                }
            }
        }.buttonStyle(.plain)
    }
}

struct COROSHealthView: View {
    @EnvironmentObject private var store: Store
    @State private var date: Date
    @State private var metric = "HRV Avg"
    @State private var duration = 7
    private let trends = ["HRV Avg","Baseline","Test RHR","Sleep HR Avg","HR Avg","Average Stress",
                          "Steps","Calories","Recovery","Short-Term Load","Long-Term Load","Load Ratio","Weight"]

    init(date: Date = Date()) { _date = State(initialValue: date) }

    private var health: COROSHealth { store.plan.corosHealth }
    private var key: String { Plan.key(date) }
    private var fields: COROSHealth.Fields { health.days[key] ?? [:] }

    var body: some View {
        List {
            Section {
                DatePicker("查看日期", selection: $date, in: ...Date(), displayedComponents: .date)
                if store.corosConnected {
                    Button(store.corosSyncing ? "同步中…" : "立即同步") { store.syncCOROS() }
                        .disabled(store.corosSyncing)
                    if let status = store.corosStatus { Text(status).font(.caption) }
                } else {
                    NavigationLink("連結 COROS") { COROSTrainingView() }
                }
                if let latest = health.days.keys.filter({ $0 <= key && health.days[$0]?["HRV Avg"] != nil }).max(),
                   latest != key, let day = Plan.date(forKey: latest) {
                    Button("查看最近有 HRV 的日期 · \(Plan.displayDate(latest))") { date = day }
                }
            } footer: {
                Text("夜間 HRV 依醒來日期顯示。— 表示沒有該項紀錄。")
            }
            Section {
                VitaSummary(title: "夜間 HRV · \(Plan.displayDate(date))",
                            figure: fields["HRV Avg"] ?? "—",
                            footnote: "基準 \(fields["Baseline"] ?? "—")   ·   正常範圍 \(fields["Normal Range"] ?? "—")",
                            symbol: "waveform.path.ecg", fraction: nil)
                if fields["Evaluation"] != nil { values(["Evaluation"], in: fields) }
            }
            trend
            Section("心率與壓力") {
                values(["Test RHR","HR Avg","HR Min","HR Max","Sleep HR Avg","Sleep HR Min","Sleep HR Max",
                        "Average Stress","Relaxed","Low","Medium","High"], in: fields)
            }
            Section("日常活動與體重") {
                values(["Steps","Calories","Exercise","Weight"], in: fields)
            }
            Section("睡眠") {
                if let sleep = store.plan.corosTraining.sleep.first(where: { $0.date == key }) {
                    COROSSleepRow(sleep: sleep, showDate: false)
                }
                values(["Total","Deep","Light","REM","Awake"], in: fields)
            }
            Section("當日訓練負荷與恢復") {
                values(["Recovery","Short-Term Load","Long-Term Load","Load Ratio","Comment"], in: fields)
            }
            if !health.current.isEmpty {
                Section("最新狀態 · 不隨查看日期切換") {
                    values(health.current.keys.sorted(), in: health.current)
                }
            }
            COROSReportsSection(date: date)
            Section("各項最近更新時間") {
                ForEach(COROSHealth.Source.allCases, id: \.rawValue) { source in
                    LabeledContent(source.rawValue, value: health.updated[source.rawValue]?.formatted(date: .numeric, time: .shortened) ?? "—")
                }
                if store.corosConnected {
                    Button("重新同步近 30 天健康與歷史活動") { store.syncCOROS(restartHistory: true) }
                        .disabled(store.corosSyncing)
                }
            }
        }
        .vitaPage()
        .navigationTitle("COROS 健康")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func values(_ keys: [String], in data: COROSHealth.Fields) -> some View {
        ForEach(keys, id: \.self) { name in
            let value = data[name] ?? "—"
            LabeledContent(Self.labels[name] ?? name, value: Self.translations[value] ?? value)
                .monospacedDigit()
        }
    }

    private struct Point: Identifiable {
        let id: Date
        let value: Double
    }

    private var points: [Point] {
        let calendar = Calendar(identifier: .gregorian)
        return (0..<duration).reversed().compactMap { offset -> Point? in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: date)),
                  let value = COROSHealth.number(health.days[Plan.key(day)]?[metric]) else { return nil }
            return Point(id: day, value: value)
        }
    }

    private var trend: some View {
        let series = points
        let first = Calendar(identifier: .gregorian).date(byAdding: .day, value: 1 - duration, to: date) ?? date
        let end = Calendar.current.dateInterval(of: .day, for: date)?.end ?? date
        return Section("截至所選日期的趨勢") {
            Picker("指標", selection: $metric) {
                ForEach(trends, id: \.self) { name in Text(Self.labels[name] ?? name).tag(name) }
            }
            Picker("區間", selection: $duration) {
                Text("7 天").tag(7)
                Text("30 天").tag(30)
            }.pickerStyle(.segmented)
            if series.isEmpty {
                Text("這段期間尚無資料").foregroundStyle(.secondary)
            } else {
                Chart(series) { point in
                    BarMark(x: .value("日期", point.id, unit: .day), y: .value("數值", point.value))
                        .foregroundStyle(Color.ritualGreen.gradient)
                        .cornerRadius(4)
                }
                .chartXScale(domain: Calendar.current.startOfDay(for: first)...end)
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: .dateTime.month().day())
                } }
                .frame(height: 165)
                DisclosureGroup("每日數值 · \(series.count) 天有紀錄") {
                    ForEach(Array(series.reversed())) { point in
                        LabeledContent(Plan.displayDate(point.id), value: health.days[Plan.key(point.id)]?[metric] ?? "—")
                    }
                }
            }
        }
    }

    private static let labels = [
        "HRV Avg":"平均 HRV（ms）", "Baseline":"個人基準（ms）", "Normal Range":"正常範圍", "Evaluation":"COROS 評估",
        "Test RHR":"測試靜息心率（bpm）", "HR Avg":"平均心率（bpm）","HR Min":"最低心率","HR Max":"最高心率",
        "Sleep HR Avg":"睡眠平均心率（bpm）","Sleep HR Min":"睡眠最低心率","Sleep HR Max":"睡眠最高心率",
        "Average Stress":"平均壓力","Relaxed":"放鬆","Low":"低壓力","Medium":"中壓力","High":"高壓力",
        "Steps":"步數","Calories":"熱量（kcal）","Exercise":"運動時間","Weight":"體重（kg）",
        "Total":"總睡眠","Deep":"深睡","Light":"淺睡","REM":"快速動眼期","Awake":"清醒",
        "Short-Term Load":"短期負荷","Long-Term Load":"長期負荷","Load Ratio":"負荷比","Comment":"訓練評估",
        "Recovery":"恢復（%）","Level":"恢復狀態","Estimated Full Recovery":"預估完全恢復",
        "HRV Baseline":"日常 HRV 基準","Resting HR (current)":"目前靜息心率","VO2max":"最大攝氧量",
        "Running Level":"跑步能力","Threshold Pace":"乳酸閾值配速","Threshold HR":"乳酸閾值心率",
        "Threshold Heart Rate":"乳酸閾值心率","5 km Prediction":"5K 預測","10 km Prediction":"10K 預測",
        "Half Marathon Prediction":"半馬預測","Marathon Prediction":"全馬預測"
    ]
    private static let translations = ["Normal":"正常","Low":"偏低","High":"偏高","Fresh":"已恢復","Optimized":"最佳化"]
}
