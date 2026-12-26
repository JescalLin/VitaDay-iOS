import SwiftUI
import WidgetKit

enum TrainingFeature {
    case race, challenge, training, mileage, health

    var tint: Color {
        switch self {
        case .health: return .vitaCoral
        case .race: return .vitaPurple
        case .training, .challenge: return .ritualGreen
        case .mileage: return .hydrationBlue
        }
    }

    var info: (kind: String, title: String, symbol: String, route: RitualDestination, detail: String) {
        switch self {
        case .health: return (PlanRepository.healthKind, "COROS 健康", "waveform.path.ecg", .health, "今日夜間 HRV、靜息心率與恢復。")
        case .race: return (PlanRepository.raceKind, "賽事倒數", "flag.checkered", .races, "下一場比賽、日期和目標配速。")
        case .challenge: return (PlanRepository.challengeKind, "星航 66", "sparkles", .challenge, "查看第幾天，逐項完成今日任務。")
        case .training: return (PlanRepository.trainingKind, "今日課表", "figure.run", .today, "查看訓練安排並打卡，優先顯示 COROS 課表。")
        case .mileage: return (PlanRepository.mileageKind, "跑量進度", "chart.bar.fill", .mileage, "本週和本月跑量，以及每週目標進度。")
        }
    }
}

protocol TrainingWidgetFeature {
    static var feature: TrainingFeature { get }
}

enum HealthWidgetFeature: TrainingWidgetFeature { static let feature = TrainingFeature.health }
enum RaceWidgetFeature: TrainingWidgetFeature { static let feature = TrainingFeature.race }
enum ChallengeWidgetFeature: TrainingWidgetFeature { static let feature = TrainingFeature.challenge }
enum SessionWidgetFeature: TrainingWidgetFeature { static let feature = TrainingFeature.training }
enum MileageWidgetFeature: TrainingWidgetFeature { static let feature = TrainingFeature.mileage }

struct TrainingWidget<Kind: TrainingWidgetFeature>: Widget {
    private var feature: TrainingFeature { Kind.feature }

    init() {}

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: feature.info.kind, provider: CheckInTimeline(feature: feature)) { entry in
            TrainingTile(entry: entry, feature: feature)
                .widgetURL(feature.info.route.url)
                .containerBackground(for: .widget) {
                    VitaWidgetBackground(tint: feature.tint)
                }
        }
        .configurationDisplayName(Text(feature.info.title))
        .description(Text(feature.info.detail))
        .supportedFamilies(families)
    }

    private var families: [WidgetFamily] {
        switch feature {
        case .race: return [.systemSmall, .systemMedium, .accessoryRectangular]
        case .challenge: return [.systemSmall, .systemMedium, .systemLarge]
        default: return [.systemSmall, .systemMedium]
        }
    }
}

private struct TrainingTile: View {
    @Environment(\.widgetFamily) private var family
    let entry: CheckInWidgetEntry
    let feature: TrainingFeature

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if family != .accessoryRectangular {
                HStack(spacing: 5) {
                    Label(feature.info.title, systemImage: feature.info.symbol)
                        .font(.caption.bold()).foregroundStyle(feature.tint)
                    Spacer(minLength: 0)
                    if family != .systemSmall {
                        Text(entry.date, format: .dateTime.month().day())
                            .font(.caption2.bold()).foregroundStyle(.secondary)
                    }
                }
            }
            switch entry.availability {
            case .available:
                switch feature {
                case .health: health
                case .race: race
                case .challenge: challenge
                case .training: training
                case .mileage: mileage
                }
            case .quickLinks: Text("開啟\(feature.info.title)").font(.headline)
            case .setupRequired: Text("請先開啟 VitaDay")
            case .unavailable: Text("暫時無法讀取，點此開啟 App")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .tint(feature.tint)
        .minimumScaleFactor(0.75)
        .monospacedDigit()
        .lineLimit(1)
    }

    private var health: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("HRV").font(.caption.bold()).foregroundStyle(.secondary)
                Text(entry.health["HRV Avg"] ?? "—").font(.system(.title2, design: .rounded, weight: .bold))
            }
            Text("靜息心率 " + (entry.health["Test RHR"] ?? "—"))
            Text("恢復 " + (entry.health["Recovery"] ?? "—"))
            if family == .systemMedium {
                Text("正常範圍 " + (entry.health["Normal Range"] ?? "—") + " · 壓力 " + (entry.health["Average Stress"] ?? "—"))
            }
        }.font(.caption).privacySensitive()
    }

    @ViewBuilder private var race: some View {
        if let race = entry.race {
            Text(race.name).font(.headline)
            Text(race.countdown(from: entry.date))
                .font(family == .accessoryRectangular ? Font.caption.bold() : Font.title2.bold())
            if family != .accessoryRectangular {
                Text("\(Plan.displayDate(race.day)) · \(race.distance.rawValue)").font(.caption)
                if let pace = race.targetPace { Text("目標 \(pace)").font(.caption.bold()) }
            }
        } else {
            Text("新增賽事").font(.headline)
        }
    }

    @ViewBuilder private var training: some View {
        if let session = entry.training {
            Text(session.title).font(.headline).lineLimit(2)
            if entry.finished {
                Label("已完成", systemImage: "checkmark.circle.fill").font(.caption.bold())
            } else if session.canCheckIn {
                Button(intent: FinishTrainingIntent(workout: session.title, date: entry.date)) {
                    Label("完成打卡", systemImage: "checkmark").font(.caption.bold())
                }.buttonStyle(.bordered)
            }
            if family == .systemMedium, let next = entry.tomorrow {
                Text("明日 · \(next)").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var mileage: some View {
        if let summary = entry.mileage {
            Text(String(format: "本週 %.1f km", summary.week)).font(.system(.title3, design: .rounded, weight: .bold))
            if let target = summary.target {
                ProgressView(value: min(summary.week, Double(target)), total: Double(target))
            }
            Text(summary.goalText).font(.caption.bold())
            Text(String(format: "本月 %.1f km", summary.month)).font(.caption)
            if family == .systemMedium { Text("COROS 已同步紀錄").font(.caption2).foregroundStyle(.secondary) }
        }
    }

    @ViewBuilder private var challenge: some View {
        if let round = entry.challenge {
            let day = round.day(on: entry.date)
            if (1...Operation66.duration).contains(day) {
                let done = round.checks[day] ?? []
                let pending = round.tasks.indices.filter { !done.contains($0) }
                let limit = family == .systemLarge ? 6 : (family == .systemMedium ? 2 : 1)
                Text("第 \(day) 天 · \(done.count)/\(round.tasks.count)").font(.subheadline.bold())
                ProgressView(value: Double(done.count), total: Double(round.tasks.count))
                if pending.isEmpty {
                    Label("星卡已解鎖 · Lv. \(1 + round.xp(through: day)/150)", systemImage: "sparkles").font(.caption.bold())
                }
                ForEach(Array(pending.prefix(limit)), id: \.self) { index in
                    Button(intent: FinishHabitIntent(round: round.id, task: index, date: entry.date, title: round.mission(day, index).title)) {
                        Label(round.mission(day, index).title, systemImage: "circle")
                            .font(.caption).frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                    }.buttonStyle(.plain).privacySensitive()
                }
            } else {
                Text(day > 66 ? "本輪已結束" : "尚未開始").font(.headline)
            }
        } else {
            Text("出發探索星島").font(.headline)
        }
    }
}
