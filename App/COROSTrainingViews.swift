import SwiftUI
import UIKit

private let trainingColor = Color.orange
private let sleepColor = Color.indigo

struct COROSTodayCard: View {
    @EnvironmentObject private var store: Store
    let date: Date

    var body: some View {
        let key = Plan.key(date)
        let workouts = store.plan.corosTraining.scheduled.filter { $0.date == key }
        let sleep = store.plan.corosTraining.sleepForTodayPage(on: date)

        if !workouts.isEmpty || sleep != nil {
            VStack(spacing: 12) {
                if !workouts.isEmpty {
                    COROSPanel {
                        COROSHeading("COROS 課表", icon: "figure.run", tint: trainingColor)
                        ForEach(workouts) { workout in
                            if workout.id != workouts.first?.id { Divider() }
                            COROSWorkoutRow(workout: workout, scheduled: true, showDate: false)
                        }
                    }
                }
                if let sleep {
                    COROSPanel {
                        COROSHeading("COROS 睡眠", icon: "moon.stars.fill", tint: sleepColor)
                        COROSSleepRow(sleep: sleep)
                    }
                }
            }
        }
    }
}

struct COROSTrainingView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var pendingLogin: COROSClient.Login?
    @State private var working = false
    @State private var message: String?
    @State private var selection: Category = .schedule

    private enum Category: String, CaseIterable {
        case schedule = "課表"
        case activities = "活動"
        case sleep = "睡眠"
    }

    private var busy: Bool { working || store.corosSyncing }

    var body: some View {
        let training = store.plan.corosTraining

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                connectionCard(lastImport: training.lastImport)
                COROSHealthCard(date: Date())

                Picker("COROS 紀錄", selection: $selection) {
                    ForEach(Category.allCases, id: \.self) { category in
                        Text(category.rawValue).tag(category)
                    }
                }
                .pickerStyle(.segmented)

                switch selection {
                case .schedule:
                    let today = Plan.key(Date())
                    let upcoming = training.scheduled.filter { $0.date >= today }.sorted { $0.date < $1.date }
                    workoutHistory(upcoming, scheduled: true)
                case .activities:
                    workoutHistory(training.completed.sorted { $0.date > $1.date }, scheduled: false)
                case .sleep:
                    sleepHistory(training.sleep.sorted { $0.date > $1.date })
                }
            }
            .padding(18)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background { VitaBackdrop() }
        .navigationTitle("COROS 訓練")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && pendingLogin != nil {
                Task { await finishLogin() }
            }
        }
    }

    private func connectionCard(lastImport: Date?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "waveform.path.ecg")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.orange)
                    .padding(10)
                    .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 5) {
                    Text(connectionTitle)
                        .font(.system(.title3, design: .rounded).weight(.bold))
                        .accessibilityAddTraits(.isHeader)

                    if busy {
                        ProgressView(syncProgressTitle)
                            .tint(.white)
                            .font(.caption)
                    } else if let lastImport {
                        Text("上次更新 \(Plan.displayDate(lastImport)) \(lastImport.formatted(date: .omitted, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.76))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if store.corosConnected {
                    Menu {
                        Button("中斷連結", role: .destructive) {
                            message = nil
                            store.disconnectCOROS()
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.title2)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .tint(.white)
                    .accessibilityLabel("連結選項")
                    .disabled(busy)
                }
            }

            if let status = message ?? store.corosStatus {
                Text(status)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.88))
            } else if store.corosConnected {
                Text("開啟 VitaDay 時會自動同步")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.76))
            }

            connectionActions
                .disabled(busy)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .background {
            RoundedRectangle(cornerRadius: 22)
                .fill(LinearGradient(
                    colors: [Color(red: 0.15, green: 0.20, blue: 0.24), Color(red: 0.08, green: 0.12, blue: 0.16)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
        }
    }

    private var connectionTitle: String {
        if pendingLogin != nil { return "等待 COROS 授權" }
        if store.corosConnected { return "已連結 COROS" }
        return "COROS 帳號"
    }

    private var syncProgressTitle: String {
        if let progress = store.corosHistoryProgress { return progress }
        return store.corosSyncing ? "正在同步 COROS" : "正在連結 COROS"
    }

    @ViewBuilder private var connectionActions: some View {
        if let login = pendingLogin {
            VStack(alignment: .leading, spacing: 10) {
                Button("已完成授權") { Task { await finishLogin() } }
                    .buttonStyle(COROSPrimaryButton())
                Link("開啟 COROS 授權頁面", destination: login.loginURL)
                Button("取消連結", role: .cancel) {
                    pendingLogin = nil
                    message = nil
                }
            }
            .tint(.white)
            .font(.subheadline)
        } else {
            Button {
                if store.corosConnected {
                    message = nil
                    store.syncCOROS()
                } else {
                    Task { await connect() }
                }
            } label: {
                Label(store.corosConnected ? "立即同步" : "連結 COROS",
                      systemImage: store.corosConnected ? "arrow.clockwise" : "link")
            }
            .buttonStyle(COROSPrimaryButton())
        }
    }

    @ViewBuilder private func workoutHistory(_ workouts: [COROSWorkout], scheduled: Bool) -> some View {
        let title = scheduled ? "接下來的課表" : "已完成活動"
        COROSHeading(title, icon: scheduled ? "calendar" : "figure.run", tint: trainingColor)
        if workouts.isEmpty {
            COROSPanel {
                Text(scheduled ? "目前沒有已匯入的課表。" : "目前沒有已匯入的活動。")
                    .foregroundStyle(.secondary)
            }
        }
        ForEach(workouts) { workout in
            COROSPanel {
                COROSWorkoutRow(workout: workout, scheduled: scheduled)
            }
        }
    }

    @ViewBuilder private func sleepHistory(_ nights: [COROSSleep]) -> some View {
        if !nights.isEmpty {
            COROSSleepTrend(nights: nights)
        }
        COROSHeading("睡眠紀錄", icon: "moon.stars.fill", tint: sleepColor)
        if nights.isEmpty {
            COROSPanel {
                Text("目前沒有已同步的睡眠紀錄。")
                    .foregroundStyle(.secondary)
            }
        } else {
            Text("依 COROS 的起床日期顯示")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        ForEach(nights) { sleep in
            COROSPanel {
                COROSSleepRow(sleep: sleep)
            }
        }
    }

    private func connect() async {
        guard !working else { return }
        working = true
        defer { working = false }
        message = nil
        do {
            let login = try await COROSClient.beginLogin()
            pendingLogin = login
            openURL(login.loginURL)
        } catch {
            message = error.localizedDescription
        }
    }

    private func finishLogin() async {
        guard !working, let login = pendingLogin else { return }
        working = true
        defer { working = false }
        message = nil
        do {
            guard try await COROSClient.finishLogin(login) else {
                message = "請先在 COROS 完成授權，再回到 VitaDay。"
                return
            }
            pendingLogin = nil
            store.syncCOROS(restartHistory: true)
        } catch {
            if case .some(.authorizationExpired) = error as? COROSClient.Failure {
                pendingLogin = nil
            }
            message = error.localizedDescription
        }
    }
}

private struct COROSPanel<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(VitaSurface())
    }
}

private struct COROSHeading: View {
    let title: String
    let icon: String
    let tint: Color

    init(_ title: String, icon: String, tint: Color) {
        self.title = title
        self.icon = icon
        self.tint = tint
    }

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

private struct COROSPrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.horizontal, 12)
            .background(.white, in: RoundedRectangle(cornerRadius: 12))
            .opacity(configuration.isPressed || !isEnabled ? 0.76 : 1)
    }
}

struct COROSWorkoutRow: View {
    let workout: COROSWorkout
    let scheduled: Bool
    var showDate = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showDate { COROSDateLabel(key: workout.date) }
            if scheduled && workout.id.hasPrefix("course-") {
                COROSCourseLink(workout: workout)
            }
            if !scheduled, let sport = workout.sportType, workout.id.hasPrefix("activity-") {
                NavigationLink("查看活動數據與分圈") {
                    COROSActivityReports(label: String(workout.id.dropFirst(9)), sport: sport)
                }.font(.subheadline)
            }
            Text(workout.name)
                .font(.system(.title3, design: .rounded).weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)

            if workout.distanceKM != nil || workout.durationSeconds != nil {
                WellnessMetricGroup {
                    if let distance = workout.distanceKM {
                        WellnessMetric(label: "距離",
                                    value: "\(distance.formatted(.number.precision(.fractionLength(0...2)))) km")
                    }
                    if let seconds = workout.durationSeconds {
                        WellnessMetric(label: scheduled ? "預估時間" : "耗時", value: wellnessDuration(seconds: seconds))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct COROSSleepRow: View {
    let sleep: COROSSleep
    var showDate = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if showDate { COROSDateLabel(key: sleep.date) }

            if sleep.totalMinutes != nil || sleep.score != nil {
                WellnessMetricGroup {
                    if let minutes = sleep.totalMinutes {
                        WellnessMetric(label: "總睡眠", value: wellnessDuration(seconds: minutes * 60))
                    }
                    if let score = sleep.score {
                        WellnessMetric(label: "睡眠分數", value: "\(score)")
                    }
                }
            }

            if let window = sleep.mainWindow {
                sleepWindow(window, label: "主睡眠", symbol: "bed.double")
            }
            ForEach(sleep.napWindows ?? [], id: \.self) { window in
                sleepWindow(window, label: "小睡", symbol: "moon.zzz")
            }

            if let deep = sleep.deepPercent {
                COROSSleepStage(label: "深層", percent: deep, tint: .indigo)
            }
            if let light = sleep.lightPercent {
                COROSSleepStage(label: "淺層", percent: light, tint: .blue)
            }
            if let rem = sleep.remPercent {
                COROSSleepStage(label: "REM", percent: rem, tint: .purple)
            }
            if let awake = sleep.awakePercent {
                COROSSleepStage(label: "清醒", percent: awake, tint: .orange)
            }

            let summary = self.summary
            if !summary.isEmpty {
                Text(summary)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sleepWindow(_ window: String, label: String, symbol: String) -> some View {
        let dates = window.components(separatedBy: " - ").map(Plan.displayDate).joined(separator: " – ")
        return Label("\(label) \(dates)", systemImage: symbol)
            .font(.footnote)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var summary: String {
        var details: [String] = []
        if let main = sleep.mainMinutes, main != sleep.totalMinutes {
            details.append("主睡眠 \(wellnessDuration(seconds: main * 60))")
        }
        if let period = sleep.mainPeriodMinutes, period != sleep.mainMinutes {
            details.append("主睡眠含清醒 \(wellnessDuration(seconds: period * 60))")
        }
        if let awake = sleep.awakeMinutes {
            details.append("清醒 \(wellnessDuration(seconds: awake * 60))")
        }
        if let count = sleep.awakeCount {
            details.append("醒來 \(count) 次")
        }
        if let nap = sleep.napMinutes, nap > 0 {
            details.append("小睡 \(wellnessDuration(seconds: nap * 60))")
        }
        return details.joined(separator: " · ")
    }
}

private struct COROSSleepTrend: View {
    let nights: [COROSSleep]

    var body: some View {
        let calendar = Calendar(identifier: .gregorian)
        let today = Date()
        let days = (-6...0).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: today).map(Plan.key)
        }
        let samples = nights.compactMap { night -> WellnessChartSample? in
            guard days.contains(night.date), let minutes = night.totalMinutes else { return nil }
            return WellnessChartSample(date: night.date, value: Double(minutes) / 60,
                                       spokenValue: wellnessDuration(seconds: minutes * 60))
        }
        if !samples.isEmpty {
            COROSPanel {
                COROSHeading("近 7 天睡眠", icon: "chart.bar.fill", tint: sleepColor)
                WellnessBarChart(title: "近 7 天睡眠時長", dates: days, samples: samples,
                                 unit: "h", tint: sleepColor)
            }
        }
    }
}

private struct COROSSleepStage: View {
    let label: String
    let percent: Int
    let tint: Color
    @ScaledMetric(relativeTo: .caption) private var labelWidth: CGFloat = 38

    var body: some View {
        HStack(spacing: 10) {
            Text(label)
                .frame(width: labelWidth, alignment: .leading)
            ProgressView(value: Double(percent), total: 100)
                .tint(tint)
                .accessibilityHidden(true)
            Text("\(percent)%")
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .font(.caption.weight(.medium))
        .accessibilityElement(children: .combine)
    }
}

private struct COROSDateLabel: View {
    let key: String

    var body: some View {
        Label(Plan.displayDate(key), systemImage: "calendar")
            .font(.caption.weight(.medium))
            .monospacedDigit()
            .foregroundStyle(.secondary)
    }
}
