import Charts
import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var store: Store
    @State private var period = Period.week

    private enum Period: Int, CaseIterable {
        case week = 7
        case month = 30

        var title: String { "近 \(rawValue) 天" }
    }

    var body: some View {
        let history = WellnessHistory(plan: store.plan)
        let days = history.recentDays(count: period.rawValue)
        let summary = WellnessSummary(days: days, waterGoal: store.plan.hydration.dailyGoal)
        let recent = days.reversed().filter(\.hasRecords)

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                Picker("統計區間", selection: $period) {
                    ForEach(Period.allCases, id: \.self) { period in
                        Text(period.title).tag(period)
                    }
                }
                .pickerStyle(.segmented)

                waterCard(summary)
                sleepCard(summary)
                RunningMileageView(activities: store.plan.corosTraining.completed)
                measurementCard(summary.measurements)

                HStack {
                    Text("每日紀錄").font(.headline).accessibilityAddTraits(.isHeader)
                    Spacer()
                    NavigationLink("全部歷史") { AllHistoryView() }
                        .font(.subheadline)
                }
                if recent.isEmpty {
                    Text("這段期間還沒有紀錄。").foregroundStyle(.secondary)
                }
                ForEach(recent) { day in
                    NavigationLink {
                        WellnessDayView(day: day)
                    } label: {
                        RitualCard { WellnessDayRow(day: day, showsChevron: true) }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(18)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(Color.ritualGreen.opacity(0.05))
        .navigationTitle("紀錄")
    }

    private func waterCard(_ summary: WellnessSummary) -> some View {
        let samples = summary.days.compactMap { day in
            day.waterML.map { WellnessChartSample(date: day.date, value: Double($0), spokenValue: "\($0) 毫升") }
        }
        return RitualCard {
            VStack(alignment: .leading, spacing: 12) {
                heading("飲水", icon: "drop.fill", tint: .hydrationBlue)
                if let average = summary.waterAverage {
                    WellnessMetricGroup {
                        WellnessMetric(label: "總量", value: "\(summary.waterTotal.formatted()) mL")
                        WellnessMetric(label: "有紀錄日平均", value: "\(average.formatted()) mL")
                    }
                    WellnessBarChart(title: "每日飲水量", dates: summary.days.map(\.date),
                                     samples: samples, unit: "mL", tint: .hydrationBlue,
                                     target: Double(summary.waterGoal))
                    Text("以目前目標 \(summary.waterGoal.formatted()) mL 計，\(summary.waterDays) 天有紀錄，\(summary.goalDays) 天達標。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Text("這段期間還沒有飲水打卡。").foregroundStyle(.secondary)
                }
            }
        }
    }

    private func sleepCard(_ summary: WellnessSummary) -> some View {
        let samples = summary.days.compactMap { day -> WellnessChartSample? in
            guard let minutes = day.sleep?.totalMinutes else { return nil }
            return WellnessChartSample(date: day.date, value: Double(minutes) / 60,
                                       spokenValue: wellnessDuration(seconds: minutes * 60))
        }
        return RitualCard {
            VStack(alignment: .leading, spacing: 12) {
                heading("COROS 睡眠", icon: "moon.stars.fill", tint: .indigo)
                if summary.sleepAverage != nil || summary.sleepScoreAverage != nil {
                    WellnessMetricGroup {
                        if let average = summary.sleepAverage {
                            WellnessMetric(label: "平均睡眠", value: wellnessDuration(seconds: average * 60))
                        }
                        if let score = summary.sleepScoreAverage {
                            WellnessMetric(label: "平均睡眠分數", value: "\(score) 分")
                        }
                    }
                    if !samples.isEmpty {
                        WellnessBarChart(title: "每日睡眠時長", dates: summary.days.map(\.date),
                                         samples: samples, unit: "h", tint: .indigo)
                        Text("按起床日期顯示，平均時長取自 \(summary.sleepDays) 天的睡眠紀錄。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("這段期間還沒有可統計的 COROS 睡眠紀錄。").foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder private func measurementCard(_ measurements: [BodyMeasurement]) -> some View {
        if !measurements.isEmpty {
            let heights = measurements.compactMap(\.heightCM)
            let weights = measurements.compactMap(\.weightKG)
            RitualCard {
                VStack(alignment: .leading, spacing: 12) {
                    heading("身高與體重", icon: "scalemass", tint: .ritualGreen)
                    WellnessMetricGroup {
                        if let height = heights.last { WellnessMetric(label: "區間最新身高", value: "\(measurementNumber(height)) cm") }
                        if let weight = weights.last { WellnessMetric(label: "區間最新體重", value: "\(measurementNumber(weight)) kg") }
                    }
                    if weights.count > 1, let first = weights.first, let last = weights.last {
                        let delta = last - first
                        Text("區間體重變化 \(delta > 0 ? "+" : "")\(measurementNumber(delta)) kg")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func heading(_ title: String, icon: String, tint: Color) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: icon).foregroundStyle(tint)
        }
        .font(.headline)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct AllHistoryView: View {
    @EnvironmentObject private var store: Store

    var body: some View {
        let days = WellnessHistory(plan: store.plan).recordedDays
        List {
            if days.isEmpty { ContentUnavailableView("尚無紀錄", systemImage: "calendar") }
            ForEach(days) { day in
                NavigationLink {
                    WellnessDayView(day: day)
                } label: {
                    WellnessDayRow(day: day)
                }
            }
        }
        .navigationTitle("全部歷史")
    }
}

private struct WellnessDayRow: View {
    let day: WellnessDay
    var showsChevron = false

    private var summary: String {
        var details: [String] = []
        if let waterML = day.waterML {
            details.append("\(waterML.formatted()) mL")
        }
        if let sleep = day.sleep {
            if let minutes = sleep.totalMinutes {
                details.append("睡眠 \(wellnessDuration(seconds: minutes * 60))")
            } else {
                details.append("COROS 睡眠")
            }
        }
        if day.workout != nil {
            details.append("運動已完成")
        }
        if !day.activities.isEmpty {
            details.append("COROS \(day.activities.count) 筆")
        }
        if !day.measurements.isEmpty {
            details.append("身高體重")
        }
        return details.joined(separator: " · ")
    }

    var body: some View {
        let summary = self.summary
        let medication = day.medicationCheckIns
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(Plan.displayDate(day.date)).font(.headline.monospacedDigit())
                if !summary.isEmpty {
                    Text(summary).font(.subheadline).foregroundStyle(.secondary)
                }
                medicationLine("已服用", state: "taken", entries: medication)
                medicationLine("略過", state: "skipped", entries: medication)
            }
            Spacer(minLength: 0)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder private func medicationLine(_ title: String, state: String, entries: [CheckEntry]) -> some View {
        let names = entries.filter { $0.state == state }.map(\.item.name)
        if !names.isEmpty {
            Label("\(title) \(names.joined(separator: "、"))", systemImage: "pill")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }
}

private struct WellnessDayView: View {
    let day: WellnessDay

    var body: some View {
        List {
            if let volume = day.waterML {
                Section("飲水 · \(volume.formatted()) mL") {
                    ForEach(day.drinks.reversed()) { drink in
                        LabeledContent(drink.name, value: "\(drink.milliliters) mL")
                    }
                }
            }
            if let sleep = day.sleep {
                Section("COROS 睡眠") { COROSSleepRow(sleep: sleep, showDate: false) }
            }
            if day.workout != nil || day.medication != nil || !day.activities.isEmpty {
                Section("運動") {
                    if let workout = day.workout {
                        Label("\(workout.title) · 已完成", systemImage: "checkmark.circle.fill")
                        LabeledContent("打卡時間", value: "\(Plan.displayDate(workout.completedAt)) \(workout.completedAt.formatted(date: .omitted, time: .shortened))")
                    } else if let plan = day.medication {
                        LabeledContent("安排", value: plan.workout)
                    }
                    ForEach(day.activities) { workout in
                        COROSWorkoutRow(workout: workout, scheduled: false, showDate: false)
                    }
                }
            }
            if let medication = day.medication, !medication.entries.isEmpty {
                Section("用藥") {
                    ForEach(medication.entries) { entry in
                        let state = entry.state == "taken" ? "已服用" : entry.state == "skipped" ? "略過" : "未打卡"
                        LabeledContent {
                            Text(state).foregroundStyle(.secondary)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.item.name)
                                if !entry.item.dose.isEmpty {
                                    Text(entry.item.dose).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            if !day.measurements.isEmpty {
                Section("身高與體重") {
                    ForEach(day.measurements) { entry in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(entry.date, style: .time).font(.caption).foregroundStyle(.secondary)
                            if let height = entry.heightCM { LabeledContent("身高", value: "\(measurementNumber(height)) cm") }
                            if let weight = entry.weightKG { LabeledContent("體重", value: "\(measurementNumber(weight)) kg") }
                        }
                    }
                }
            }
        }
        .navigationTitle(Plan.displayDate(day.date))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct WellnessChartSample: Identifiable {
    let date: String
    let value: Double
    let spokenValue: String

    var id: String { date }
}

struct WellnessBarChart: View {
    let title: String
    let dates: [String]
    let samples: [WellnessChartSample]
    let unit: String
    let tint: Color
    let target: Double?
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 150

    init(title: String, dates: [String], samples: [WellnessChartSample], unit: String, tint: Color, target: Double? = nil) {
        self.title = title
        self.dates = dates
        self.samples = samples
        self.unit = unit
        self.tint = tint
        self.target = target
    }

    private var axisDates: [String] {
        guard dates.count > 2 else { return dates }
        return [dates[0], dates[dates.count / 2], dates[dates.count - 1]]
    }

    var body: some View {
        Chart {
            ForEach(samples) { sample in
                BarMark(x: .value("日期", sample.date), y: .value(unit, sample.value))
                    .cornerRadius(4)
                    .foregroundStyle(tint.gradient)
                    .accessibilityLabel(Text(Plan.displayDate(sample.date)))
                    .accessibilityValue(Text(sample.spokenValue))
            }
            if let target {
                RuleMark(y: .value("每日目標", target))
                    .foregroundStyle(tint.opacity(0.65))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .accessibilityLabel("每日目標")
                    .accessibilityValue(Text("\(target, format: .number) \(unit)"))
            }
        }
        .chartXScale(domain: dates, range: .plotDimension(padding: 14))
        .chartXAxis {
            AxisMarks(values: axisDates) { value in
                AxisValueLabel(centered: true, collisionResolution: .greedy(priority: 0, minimumSpacing: 10),
                               orientation: .horizontal) {
                    if let key = value.as(String.self) {
                        Text(String(Plan.displayDate(key).dropFirst(5)))
                            .font(.caption2.monospacedDigit())
                            .fixedSize()
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let amount = value.as(Double.self) {
                        Text("\(amount, format: .number.precision(.fractionLength(0...1))) \(unit)")
                    }
                }
            }
        }
        .frame(height: height)
        .accessibilityLabel(Text(title))
    }
}

struct WellnessMetricGroup<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        layout { content }
    }
}

struct WellnessMetric: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value)
                .font(.system(.headline, design: .rounded).weight(.semibold))
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 11))
        .accessibilityElement(children: .combine)
    }
}

private func measurementNumber(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(0...2)))
}

func wellnessDuration(seconds: Int) -> String {
    let hours = seconds / 3_600
    let minutes = (seconds / 60) % 60
    let remainder = seconds % 60
    var fields: [String] = []
    if hours > 0 { fields.append("\(hours) 小時") }
    if minutes > 0 || seconds == 0 { fields.append("\(minutes) 分") }
    if remainder > 0 { fields.append("\(remainder) 秒") }
    return fields.joined(separator: " ")
}
