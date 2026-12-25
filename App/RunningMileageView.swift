import SwiftUI

struct RunningMileageView: View {
    let activities: [COROSWorkout]
    @State private var selectedDate = Date()
    @State private var choosingDate = false

    private let calendar = RunningMileage.calendar
    private let weekdays = ["一", "二", "三", "四", "五", "六", "日"]
    private let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 3), count: 7)

    var body: some View {
        let mileage = RunningMileage(activities: activities)
        RitualCard {
            VStack(alignment: .leading, spacing: 12) {
                Label("運動", systemImage: "figure.run")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                if let month = calendar.dateInterval(of: .month, for: selectedDate),
                   let week = calendar.dateInterval(of: .weekOfYear, for: selectedDate) {
                    monthHeader(month)
                    monthGrid(month, mileage: mileage)
                    mileageTotals(mileage, month: month, week: week)
                }
            }
        }
        .sheet(isPresented: $choosingDate) {
            RecordDatePicker(date: selectedDate) { selectedDate = $0 }
        }
    }

    private func monthHeader(_ month: DateInterval) -> some View {
        HStack {
            Button {
                changeMonth(by: -1, from: month)
            } label: {
                Image(systemName: "chevron.left").frame(minWidth: 36, minHeight: 36)
            }
            .accessibilityLabel("上一個月")
            .disabled(Plan.key(month.start) <= COROSTraining.earliestActivityDay)

            Spacer(minLength: 2)
            Button {
                choosingDate = true
            } label: {
                Label(String(Plan.displayDate(month.start).prefix(7)), systemImage: "calendar")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
            }
            .accessibilityHint("選擇要查看的日期")
            Spacer(minLength: 2)

            Button {
                changeMonth(by: 1, from: month)
            } label: {
                Image(systemName: "chevron.right").frame(minWidth: 36, minHeight: 36)
            }
            .accessibilityLabel("下一個月")
            .disabled(month.end > Date())
        }
        .buttonStyle(.borderless)
        .tint(.orange)
    }

    private func monthGrid(_ month: DateInterval, mileage: RunningMileage) -> some View {
        let offset = Plan.weekday(month.start)
        let days = calendar.range(of: .day, in: .month, for: month.start) ?? 1..<1
        let today = calendar.startOfDay(for: Date())
        return LazyVGrid(columns: columns, spacing: 4) {
            ForEach(weekdays, id: \.self) { name in
                Text(name)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            ForEach(0..<offset, id: \.self) { _ in
                Color.clear.accessibilityHidden(true)
            }
            ForEach(days, id: \.self) { day in
                if let date = calendar.date(byAdding: .day, value: day - 1, to: month.start) {
                    dayCell(day, date: date, distance: mileage.byDay[Plan.key(date)])
                        .disabled(date > today)
                }
            }
        }
    }

    private func dayCell(_ day: Int, date: Date, distance: Double?) -> some View {
        let selected = calendar.isDate(date, inSameDayAs: selectedDate)
        let hasRun = distance != nil
        let detail = distance.map(Self.distanceText) ?? "無跑步紀錄"
        return Button {
            selectedDate = date
        } label: {
            VStack(spacing: 3) {
                Text(day.formatted())
                    .font(.caption.monospacedDigit())
                Text(hasRun ? detail : " ")
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
            }
            .frame(maxWidth: .infinity, minHeight: 40)
            .padding(.horizontal, 1)
            .background(Color.orange.opacity(selected ? 0.24 : hasRun ? 0.10 : 0),
                        in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(Plan.displayDate(date))，\(detail)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func mileageTotals(_ mileage: RunningMileage, month: DateInterval, week: DateInterval) -> some View {
        let first = String(Plan.displayDate(week.start).dropFirst(5))
        let lastDay = calendar.date(byAdding: .day, value: -1, to: week.end) ?? week.start
        let last = String(Plan.displayDate(lastDay).dropFirst(5))
        return WellnessMetricGroup {
            WellnessMetric(label: "週跑量 \(first)–\(last)", value: Self.distanceText(mileage.distance(in: week)))
            WellnessMetric(label: "月跑量", value: Self.distanceText(mileage.distance(in: month)))
        }
    }

    private func changeMonth(by offset: Int, from month: DateInterval) {
        guard let date = calendar.date(byAdding: .month, value: offset, to: month.start) else { return }
        selectedDate = calendar.isDate(date, equalTo: Date(), toGranularity: .month) ? Date() : date
    }

    private static func distanceText(_ distance: Double) -> String {
        "\(distance.formatted(.number.precision(.fractionLength(0...2))))K"
    }
}

struct MileageGoalView: View {
    @EnvironmentObject private var store: Store
    @State private var goal = ""

    var body: some View {
        let summary = MileageSummary(plan: store.plan, date: Date())
        let value = Int(goal)
        Form {
            Section {
                VitaSummary(title: "本週跑量", figure: String(format: "%.2f km", summary.week),
                            footnote: summary.target == nil ? "尚未設定每週目標" : summary.goalText,
                            symbol: "figure.run", fraction: summary.target.map { summary.week / Double($0) })
            }
            Section("COROS 已同步跑量") {
                LabeledContent("本月", value: String(format: "%.2f km", summary.month))
                if let target = summary.target {
                    ProgressView(value: min(summary.week, Double(target)), total: Double(target))
                    LabeledContent("每週 \(target) km", value: summary.goalText)
                }
            }
            Section {
                TextField("每週公里數", text: $goal).keyboardType(.numberPad)
                Button("儲存目標") {
                    store.update { $0.weeklyGoalKM = value }
                }.disabled(!(1...1000).contains(value ?? 0) || value == summary.target)
                if summary.target != nil {
                    Button("取消目標") {
                        if store.update(reloadWidgets: true, { $0.weeklyGoalKM = nil }) { goal = "" }
                    }
                }
            } footer: {
                Text("每週一歸零。只計算 COROS 已同步的跑步距離，手動打卡不會增加跑量。")
            }
            RunningMileageView(activities: store.plan.corosTraining.completed)
        }
        .vitaPage()
        .navigationTitle("跑量與每週目標")
        .onAppear { goal = store.plan.weeklyGoalKM.map { String($0) } ?? "" }
    }
}
