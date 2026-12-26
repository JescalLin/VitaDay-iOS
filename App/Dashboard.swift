import SwiftUI

struct TodayHero: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dynamicTypeSize) private var typeSize
    let date: Date

    var body: some View {
        let session = store.plan.workoutArrangement(on: date)
        let check = store.plan.workoutCheckIns[Plan.key(date)]
        VStack(alignment: .leading, spacing: 12) {
            Label(session.fromCOROS ? "手錶課表" : "運動安排", systemImage: "figure.run")
                .font(.subheadline.bold()).foregroundStyle(Color.vitaLime)
            Text(session.title)
                .font(.system(.title, design: .rounded, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.trailing, typeSize.isAccessibilitySize ? 0 : 70)
            if let check, check.title != session.title {
                Text("已打卡 · \(check.title)").font(.caption)
            }
            if store.plan.hasSyncedRun(on:date) {
                Label("已完成 · COROS 自動打卡", systemImage:"checkmark.circle.fill")
            } else if session.canCheckIn || check != nil {
                Button {
                    store.update { $0.setWorkoutCompleted(check == nil, on: date) }
                } label: {
                    Label(check == nil ? "完成運動" : "已完成 · 取消打卡",
                          systemImage: check == nil ? "circle" : "checkmark.circle.fill")
                        .font(.subheadline.bold()).padding(.horizontal, 17)
                        .frame(minHeight: 44).foregroundStyle(Color.vitaInk)
                        .background(Color.vitaLime, in: Capsule())
                }.buttonStyle(.plain)
            } else {
                Text("今天沒有安排訓練").font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .leading)
        .padding(22).foregroundStyle(.white)
        .background { VitaLandscape().opacity(typeSize.isAccessibilitySize ? 0.35 : 1).background(Color.vitaInk) }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: Color.vitaInk.opacity(0.12), radius: 10, y: 5)
    }
}

enum DailyAnchor: Hashable { case challenge, medicine }

struct TodayProgress: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let date: Date
    let scroll: ScrollViewProxy
    let record: DailyRecord

    var body: some View {
        let water = store.plan.hydration
        let total = water.total(on: date)
        let round = store.plan.challenges.last
        let day = round?.day(on: date) ?? 0
        let active = (1...Operation66.duration).contains(day)
        let count = round?.checks[day]?.count ?? 0
        let tasks = active ? (round?.tasks.count ?? 0) : 0
        let handled = record.entries.filter { $0.state != "pending" }.count
        let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            NavigationLink {
                HydrationView(initialDate: date).tint(Color.hydrationBlue)
            } label: {
                tile("飲水", "\(total) mL", total, water.dailyGoal, "drop.fill", .hydrationBlue)
            }
            Button { jump(.challenge) } label: {
                tile("升級加成", active ? "\(count) / \(tasks)" : (round == nil ? "開始" : "查看"),
                     count, tasks, "flag.fill", .ritualGreen)
            }
            Button { jump(.medicine) } label: {
                tile("保健品", record.entries.isEmpty ? "無安排" : "\(handled) / \(record.entries.count)",
                     handled, record.entries.count, "pills.fill", .vitaCoral)
            }
            .accessibilityHint("跳至服用與略過紀錄")
        }.buttonStyle(.plain)
    }

    private func jump(_ anchor: DailyAnchor) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.32)) { scroll.scrollTo(anchor, anchor: .top) }
    }

    private func tile(_ title: String, _ text: String, _ n: Int, _ target: Int, _ icon: String, _ tint: Color) -> some View {
        let wide = typeSize >= .xxLarge
        let layout = wide ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 5))
        return layout {
            VitaRing(fraction: Double(n) / Double(max(1, target)), symbol: icon, tint: tint, size: 38)
            Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            if wide { Spacer() }
            Text(text).font(.system(.subheadline, design: .rounded, weight: .bold))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.vertical, 13).padding(.horizontal, wide ? 14 : 4)
        .frame(minWidth: 0, maxWidth: .infinity).modifier(VitaSurface(radius: 19))
        .contentShape(Rectangle()).accessibilityElement(children: .combine)
        .accessibilityValue(title == "飲水" ? "目標 \(target) mL" : "")
    }
}

struct VitaMenuRow: View {
    let title: String
    let detail: String
    let symbol: String
    let tint: Color
    var body: some View {
        HStack(spacing: 13) {
            VitaGlyph(symbol: symbol, tint: tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline).foregroundStyle(.primary)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }.padding(.vertical, 4)
    }
}

extension View {
    func vitaPage() -> some View {
        scrollContentBackground(.hidden).background { VitaBackdrop() }
    }
}

struct VitaSummary: View {
    let title: String
    let figure: String
    let footnote: String
    let symbol: String
    let fraction: Double?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                copy.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                if let fraction { VitaRing(fraction: fraction, symbol: symbol, tint: .vitaLime, size: 60) }
            }
            copy
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .background(LinearGradient(colors: [.vitaInk, .vitaPine], startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label(title, systemImage: symbol).font(.subheadline.bold()).foregroundStyle(Color.vitaLime)
            Text(figure).font(.system(.title, design: .rounded, weight: .bold)).monospacedDigit()
            Text(footnote).font(.caption.weight(.medium))
        }
    }
}

struct WeekBars: View {
    let values: [Double?]
    let color: Color
    var body: some View {
        let high = max(1, values.compactMap { $0 }.max() ?? 0)
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(values.indices, id: \.self) { index in
                let value = values[index]
                Capsule().fill(value == nil ? Color.secondary.opacity(0.22) : color.opacity(index == values.count - 1 ? 1 : 0.48))
                    .frame(width: 5, height: max(3, 27 * CGFloat((value ?? 0) / high)))
            }
        }.frame(height: 27, alignment: .bottom).accessibilityHidden(true)
    }
}
