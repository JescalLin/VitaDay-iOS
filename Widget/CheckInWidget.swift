import SwiftUI
import WidgetKit

enum WidgetAvailability {
    case available, setupRequired, quickLinks, unavailable
}

struct CheckInWidgetEntry: TimelineEntry {
    let date: Date
    let availability: WidgetAvailability
    var drinks: [DrinkPreset] = []
    var volume = 0
    var dailyGoal = Hydration.defaultDailyGoal
    var pending: [CheckEntry] = []

    var health: COROSHealth.Fields = [:]
    var race: RunningRace?
    var challenge: Operation66?
    var training: WorkoutArrangement?
    var finished = false
    var tomorrow: String?
    var mileage: MileageSummary?

    init(date: Date, plan: Plan, feature: TrainingFeature?) {
        let plan = MobileSummary.applying(to: plan)
        self.date = date
        availability = .available
        switch feature {
        case .health:
            health = plan.corosHealth.days[Plan.key(date)] ?? [:]
            return
        case .race:
            race = plan.nextRace(on: date)
            return
        case .challenge:
            challenge = plan.challenges.last
            return
        case .training:
            training = plan.workoutArrangement(on: date)
            finished = plan.didCompleteWorkout(on:date) || MobileSummary.checked(on:date)
            if let next = Calendar.current.date(byAdding: .day, value: 1, to: date) {
                tomorrow = plan.workoutArrangement(on: next).title
            }
            return
        case .mileage:
            mileage = MileageSummary(plan: plan, date: date)
            return
        case nil: break
        }
        drinks = plan.hydration.presets
        volume = plan.hydration.total(on: date)
        dailyGoal = plan.hydration.dailyGoal
        pending = plan.record(date).entries.filter { $0.state == "pending" }
    }

    init(date: Date, availability: WidgetAvailability) {
        self.date = date
        self.availability = availability
    }
}

struct CheckInTimeline: TimelineProvider {
    var feature: TrainingFeature? = nil
    func placeholder(in context: Context) -> CheckInWidgetEntry {
        guard (try? PlanRepository.widget()) != nil else {
            return CheckInWidgetEntry(date: Date(), availability: .quickLinks)
        }
        var demo = Plan()
        demo.supplements = [Supplement(name: "維生素 C", dose: "1 顆")]
        let now = Date()
        demo.challenges = [Operation66(start: now, tasks: Operation66.defaults)]
        demo.workouts = Array(repeating: "輕鬆跑 30 分鐘", count: 7)
        demo.corosHealth.days[Plan.key(now)] = ["HRV Avg":"52 ms", "Test RHR":"55 bpm", "Recovery":"84 %"]
        demo.monthlyGoalKM = 30
        demo.races = [RunningRace(name: "城市半馬", day: Plan.key(now.addingTimeInterval(14 * 86400)), distance: .half)]
        return CheckInWidgetEntry(date: now, plan: demo, feature: feature)
    }

    func getSnapshot(in context: Context, completion: @escaping (CheckInWidgetEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entries(now: Date())[0])
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CheckInWidgetEntry>) -> Void) {
        let now = Date()
        let timelineEntries = entries(now: now)
        let policy: TimelineReloadPolicy
        switch timelineEntries[0].availability {
        case .available: policy = .after(midnight(after: now))
        case .quickLinks: policy = .never
        case .setupRequired, .unavailable: policy = .after(now.addingTimeInterval(15 * 60))
        }
        completion(Timeline(entries: timelineEntries, policy: policy))
    }

    private func entries(now: Date) -> [CheckInWidgetEntry] {
        do {
            let plan = try PlanRepository.widget().load()
            return [CheckInWidgetEntry(date: now, plan: plan, feature: feature),
                    CheckInWidgetEntry(date: midnight(after: now), plan: plan, feature: feature)]
        } catch PlanRepositoryError.notInitialized {
            return [CheckInWidgetEntry(date: now, availability: .setupRequired)]
        } catch PlanRepositoryError.sharedContainerUnavailable {
            return [CheckInWidgetEntry(date: now, availability: .quickLinks)]
        } catch {
            return [CheckInWidgetEntry(date: now, availability: .unavailable)]
        }
    }

    private func midnight(after date: Date) -> Date {
        Calendar.current.dateInterval(of: .day, for: date)?.end ?? date.addingTimeInterval(86_400)
    }
}

@main
struct VitaDayWidgets: WidgetBundle {
    var body: some Widget {
        CheckInWidget()
        HydrationProgressWidget()
        FitnessWidgets().body
    }
}

private struct FitnessWidgets: WidgetBundle {
    var body: some Widget {
        TrainingWidget<HealthWidgetFeature>()
        TrainingWidget<RaceWidgetFeature>()
        TrainingWidget<ChallengeWidgetFeature>()
        TrainingWidget<SessionWidgetFeature>()
        TrainingWidget<MileageWidgetFeature>()
    }
}

struct CheckInWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: PlanRepository.widgetKind, provider: CheckInTimeline()) { entry in
            CheckInWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    VitaWidgetBackground(tint: .ritualGreen)
                }
        }
        .configurationDisplayName("飲水與用藥打卡")
        .description("快速開啟飲水或今日用藥頁面。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

private struct HydrationProgressWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: PlanRepository.hydrationWidgetKind, provider: CheckInTimeline()) { entry in
            HydrationWidgetView(entry: entry)
                .widgetURL(RitualDestination.water.url)
                .containerBackground(for: .widget) {
                    VitaWidgetBackground(tint: .hydrationBlue)
                }
        }
        .configurationDisplayName("飲水進度")
        .description("查看今日飲水進度，點一下常用飲品即可打卡。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

private struct HydrationWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CheckInWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("今日飲水", systemImage: "drop.fill")
                .font(.subheadline.bold())
                .foregroundStyle(Color.hydrationBlue)
            switch entry.availability {
            case .available:
                Text("\(entry.volume) / \(entry.dailyGoal) mL")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                ProgressView(value: Double(min(entry.volume, entry.dailyGoal)), total: Double(entry.dailyGoal))
                    .tint(Color.hydrationBlue)
                    .accessibilityLabel("飲水目標進度")
                if entry.drinks.isEmpty {
                    Text("開啟 VitaDay 設定飲品").font(.caption)
                } else {
                    let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: family == .systemSmall ? 1 : 2)
                    LazyVGrid(columns: columns, spacing: 4) {
                        ForEach(entry.drinks.prefix(presetCount)) { preset in
                            Button(intent: LogDrinkIntent(preset: preset)) {
                                HStack(spacing: 4) {
                                    Label(preset.name, systemImage: preset.displayIcon.symbol)
                                        .lineLimit(1)
                                    Spacer(minLength: 2)
                                    Text("+\(preset.milliliters)").monospacedDigit()
                                }
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .frame(minHeight: 24)
                                .background(Color.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("記錄 \(preset.name) \(preset.milliliters) 毫升")
                        }
                    }
                }
            case .setupRequired:
                Text("先開啟 VitaDay 載入飲水紀錄。").font(.caption)
            case .quickLinks, .unavailable:
                Text("開啟 VitaDay 查看進度及打卡。").font(.caption)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var presetCount: Int {
        switch family {
        case .systemSmall: 2
        case .systemLarge: 8
        default: 4
        }
    }
}

private struct CheckInWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CheckInWidgetEntry

    private var limit: Int { family == .systemLarge ? 5 : 2 }

    var body: some View {
        if family == .systemSmall {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "drop.fill").font(.title2).foregroundStyle(Color.hydrationBlue)
                Text("飲水打卡").font(.headline)
                if case .available = entry.availability {
                    Text("\(entry.volume) mL").font(.subheadline.monospacedDigit())
                } else {
                    Text("開啟 VitaDay").font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .widgetURL(RitualDestination.water.url)
        } else {
            checkInContent.widgetURL(RitualDestination.today.url)
        }
    }

    @ViewBuilder private var checkInContent: some View {
        switch entry.availability {
        case .available:
            HStack(alignment: .top, spacing: 10) {
                drinks
                Divider()
                supplements.privacySensitive()
            }
            .frame(maxHeight: .infinity, alignment: .top)
        case .setupRequired:
            unavailable("先開啟 App，以載入打卡資料。")
        case .quickLinks:
            VStack(alignment: .leading, spacing: 10) {
                Text("VitaDay").font(.headline)
                shortcut("飲水打卡", symbol: "drop.fill", route: .water)
                shortcut("今日用藥", symbol: "checkmark.circle.fill", route: .today)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        case .unavailable:
            unavailable("請開啟 App 檢查今日紀錄。")
        }
    }

    private func shortcut(_ title: String, symbol: String, route: RitualDestination) -> some View {
        Link(destination: route.url) {
            HStack {
                Label(title, systemImage: symbol).font(.subheadline.weight(.medium))
                Spacer()
                Image(systemName: "chevron.right").font(.caption)
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 30)
            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
    }

    private var drinks: some View {
        VStack(alignment: .leading, spacing: 6) {
            heading("飲水", symbol: "drop.fill", route: .water)
            Text("\(entry.volume) mL").font(.subheadline.bold().monospacedDigit())
                .accessibilityLabel("今日總量 \(entry.volume) 毫升")
            ForEach(entry.drinks.prefix(limit)) { preset in
                Button(intent: LogDrinkIntent(preset: preset)) {
                    actionRow(preset.name, detail: "+\(preset.milliliters)", symbol: preset.displayIcon.symbol)
                        .foregroundStyle(Color.hydrationBlue)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("記錄\(preset.name) \(preset.milliliters) 毫升")
            }
            if entry.drinks.isEmpty {
                Link("設定飲品", destination: RitualDestination.water.url)
                    .font(.caption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var supplements: some View {
        VStack(alignment: .leading, spacing: 6) {
            heading("今日用藥", symbol: "checkmark.circle.fill", route: .today)
            Text(entry.pending.isEmpty ? "沒有待服用品項" : "待服用 \(entry.pending.count) 項")
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            ForEach(entry.pending.prefix(limit)) { record in
                let item = record.item
                let instructions = [item.time, item.dose].filter { !$0.isEmpty }.joined(separator: " · ")
                Button(intent: TakeSupplementIntent(itemID: record.id, date: entry.date)) {
                    actionRow(item.name, detail: nil, symbol: "checkmark.circle",
                              subtitle: family == .systemLarge ? instructions : "")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("將\(item.name)標記為已服用")
                .accessibilityHint(instructions)
                .privacySensitive()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func heading(_ title: String, symbol: String, route: RitualDestination) -> some View {
        Link(destination: route.url) {
            HStack(spacing: 4) {
                Label(title, systemImage: symbol).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption2)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
        }
    }

    private func actionRow(_ name: String, detail: String?, symbol: String, subtitle: String = "") -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).lineLimit(1)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if let detail { Text(detail).monospacedDigit().lineLimit(1) }
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal, 6)
        .padding(.vertical, subtitle.isEmpty ? 0 : 4)
        .frame(minHeight: 30)
        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
    }

    private func unavailable(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("飲水與用藥打卡", systemImage: "checkmark.circle").font(.headline)
            Text(message).font(.caption).foregroundStyle(.secondary)
            Link("開啟 VitaDay", destination: RitualDestination.today.url).font(.subheadline.bold())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

struct VitaWidgetBackground: View {
    let tint: Color
    var body: some View {
        LinearGradient(colors: [tint.opacity(0.12), Color.clear], startPoint: .topLeading, endPoint: .bottomTrailing)
            .background(Color.vitaSurface)
    }
}
