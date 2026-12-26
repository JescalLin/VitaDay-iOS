import SwiftUI

struct StridePaceView: View {
    @EnvironmentObject private var store: Store
    @AppStorage("Stride.km") private var km = ""
    @AppStorage("Stride.time") private var elapsed = ""
    @AppStorage("Stride.date") private var day = ""
    @AppStorage("Stride.confirm") private var maximal = false
    @State private var feeling = 0
    private var start: Date {
        let calendar = Calendar.current
        return calendar.date(byAdding: .day, value: -183, to: calendar.startOfDay(for: Date())) ?? Date()
    }
    private var runs: [COROSWorkout] {
        let from = Plan.key(start), today = Plan.key(Date())
        return store.plan.corosTraining.completed.filter {
            $0.isRunning && $0.date >= from && $0.date <= today &&
            ($0.distanceKM ?? 0) >= 1.5 && ($0.durationSeconds ?? 0) > 0
        }.sorted { $0.date > $1.date }
    }
    private var metrics: StrideMetrics? {
        guard let distance = Double(km.replacingOccurrences(of: ",", with: ".")),
              let seconds = StrideMetrics.seconds(elapsed) else { return nil }
        return StrideMetrics(km: distance, seconds: seconds)
    }
    private var eligible: Bool {
        maximal && day >= Plan.key(start) && day <= Plan.key(Date())
    }
    var body: some View {
        Form {
            Section {
                if !runs.isEmpty {
                    Menu {
                        ForEach(runs) { run in
                            Button("\(run.date) · \(run.distanceKM ?? 0, specifier: "%.2f") km · \(StrideMetrics.time(run.durationSeconds ?? 0))") {
                                maximal = false
                                day = run.date
                                km = String(run.distanceKM ?? 0)
                                elapsed = StrideMetrics.time(run.durationSeconds ?? 0)
                            }
                        }
                    } label: { Label("從 COROS 完跑紀錄帶入", systemImage: "figure.run") }
                }
                DatePicker("完賽日期", selection: Binding(get: { Plan.date(forKey: day) ?? Date() },
                    set: { day = Plan.key($0); maximal = false }), in: ...Date(), displayedComponents: .date)
                HStack {
                    Text("距離 (km)")
                    TextField("例如 10", text: $km).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                }
                HStack {
                    Text("完賽時間")
                    TextField("45:00 或 1:58:30", text: $elapsed).keyboardType(.numbersAndPunctuation).multilineTextAlignment(.trailing)
                }
                Toggle("確認為全力跑出的實際成績", isOn: $maximal)
            } header: { Text("實測成績") } footer: {
                Text("請用近半年 1.5 公里到全馬的實績。GPS 距離有誤差時，請改填賽事標準距離。目標時間不適合拿來設定強度。")
            }

            if let m = metrics {
                Section("單次估算") {
                    LabeledContent("Daniels VDOT", value: String(format: "%.2f", m.vdot))
                    LabeledContent("跑力 v4 參考", value: m.power.map { String(format: "%.2f", $0) } ?? "超出表格範圍")
                    Text("兩種量表各自計算。v4 由公開換算表插值，無法代表官方即時或當前跑力。").font(.footnote).foregroundStyle(.secondary)
                }.monospacedDigit()
                if eligible {
                    advice(m)
                    Section("訓練配速 · 分秒／公里") {
                        LabeledContent("E　輕鬆跑", value: m.easy)
                        LabeledContent("M　馬拉松", value: StrideMetrics.time(m.marathon))
                        LabeledContent("T　閾值跑", value: StrideMetrics.time(m.threshold))
                        LabeledContent("I　間歇跑", value: StrideMetrics.time(m.interval))
                        LabeledContent("R　反覆跑", value: StrideMetrics.time(m.repetition))
                        Text("以 VDOT 估算，R 為短段參考。詳盡分段與週期安排請見家庭訓練室。").font(.footnote).foregroundStyle(.secondary)
                    }.monospacedDigit()
                    Section("等效成績 · 供比較") {
                        ForEach(0..<4, id: \.self) { i in
                            LabeledContent(["5 km", "10 km", "半馬", "全馬"][i], value: StrideMetrics.time(m.equivalents[i]))
                        }
                    }.monospacedDigit()
                } else {
                    Text("確認為最近 183 天內的全力實績後，才會顯示建議配速。").foregroundStyle(.secondary)
                }
            } else if !elapsed.isEmpty && !km.isEmpty {
                Text("請確認距離與時間。分秒請用半形冒號分隔，秒數需小於 60。").foregroundStyle(.orange)
            }
            NavigationLink("備賽安排與多距離分析") { StrideTrainingView() }
        }
        .navigationTitle("跑力與配速")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if day.isEmpty { day = Plan.key(Date()) } }
        .onChange(of: km) { _, _ in maximal = false }
        .onChange(of: elapsed) { _, _ in maximal = false }
        .scrollDismissesKeyboard(.interactively)
    }

    private func advice(_ m: StrideMetrics) -> some View {
        let today = Plan.key(Date())
        let training = store.plan.corosTraining
        let session = training.scheduled.first { $0.date == today }
        let complete = training.completed.contains { $0.date == today && $0.isRunning }
        let sleep = training.sleep.first { $0.date == today }?.totalMinutes
        return Section("今日建議") {
            Picker("體感", selection: $feeling) {
                Text("正常").tag(0)
                Text("疲累").tag(1)
                Text("不適").tag(2)
            }.pickerStyle(.segmented)
            if let session { Text("今日課表 · " + session.name).font(.subheadline) }
            if feeling == 2 {
                Text("今天先暫停訓練。")
            } else if complete {
                Text("已記錄今天的跑步，今天不再加量。")
            } else if feeling == 1 || (sleep ?? 480) < 360 {
                Text("疲累或睡眠不足 6 小時，今天優先休息，跳過強度課。")
            } else if let session, session.isRunning || session.scheduleSport == .running {
                Text("依原課表執行，輕鬆跑段參考 \(m.easy)／km。").monospacedDigit()
            } else if session != nil {
                Text("照原有安排，無須另加跑步。")
            } else {
                Text("今天沒有同步到課表。若原本安排輕鬆跑，可參考 \(m.easy)／km。")
            }
            if sleep == nil { Text("今日無睡眠紀錄，未納入判斷。").font(.caption).foregroundStyle(.secondary) }
        }
    }
}
