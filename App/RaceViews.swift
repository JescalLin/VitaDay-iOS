import SwiftUI

struct RaceCountdownCard: View {
    @EnvironmentObject private var store: Store

    var body: some View {
        TimelineView(.everyMinute) { context in
            NavigationLink {
                RaceListView()
            } label: {
                RitualCard {
                    if let race = store.plan.nextRace(on: context.date) {
                        RaceRow(race: race, now: context.date)
                    } else {
                        HStack {
                            Label("新增馬拉松賽事倒數", systemImage: "figure.run")
                                .font(.headline)
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption)
                        }
                    }
                }
            }
            .buttonStyle(.plain)
        }
    }
}

private struct RaceRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    private var useVerticalLayout: Bool { typeSize >= .xxLarge }
    let race: RunningRace
    let now: Date

    var body: some View {
        let remaining = race.countdown(from: now)
        let layout = useVerticalLayout ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            VitaGlyph(symbol: "flag.checkered", tint: .vitaCoral)
            VStack(alignment: .leading, spacing: 5) {
                Text(race.name).font(.headline)
                Text("\(Plan.displayDate(race.day)) · \(race.distance.rawValue)")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            if !useVerticalLayout { Spacer(minLength: 0) }
            Text(remaining).font(.headline.monospacedDigit())
                .foregroundStyle(Color.vitaInk)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(Color.ritualMint, in: Capsule())
                .layoutPriority(1)
        }
        .multilineTextAlignment(.leading)
        .contentShape(Rectangle())
    }
}

struct RaceListView: View {
    @EnvironmentObject private var store: Store
    @State private var editing: RunningRace?
    @State private var deleting: RunningRace?

    var body: some View {
        TimelineView(.everyMinute) { context in
            let key = Plan.key(context.date)
            let sorted = store.plan.races.sorted(by: RunningRace.earlier)
            let upcoming = sorted.filter { $0.day >= key }
            let past = sorted.filter { $0.day < key }
            List {
                if let next = upcoming.first {
                    Section {
                        VitaSummary(title: next.name, figure: next.countdown(from: context.date),
                                    footnote: [Plan.displayDate(next.day), next.distance.rawValue, next.targetPace]
                                        .compactMap { $0 }.joined(separator: " · "),
                                    symbol: "flag.checkered", fraction: nil)
                    }
                }
                Button("新增賽事", systemImage: "plus.circle.fill") {
                    editing = RunningRace(name: "", day: Plan.key(Date()), distance: .half)
                }
                Section("即將開跑") {
                    if upcoming.isEmpty {
                        Text("新增比賽後，「今日」會顯示最近一場的倒數。")
                            .foregroundStyle(.secondary)
                    }
                    rows(upcoming, now: context.date)
                }
                if !past.isEmpty {
                    Section("過往賽事") {
                        rows(Array(past.reversed()), now: context.date)
                    }
                }
            }
        }
        .vitaPage()
        .navigationTitle("馬拉松賽事倒數")
        .sheet(item: $editing) { race in
            RaceEditor(race: race, isNew: !store.plan.races.contains { $0.id == race.id })
        }
        .alert("刪除賽事？", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), presenting: deleting) { race in
            Button("刪除", role: .destructive) {
                store.update { plan in
                    plan.races.removeAll { $0.id == race.id }
                }
            }
            Button("取消", role: .cancel) {}
        } message: { race in
            Text("將移除「\(race.name)」的賽事資料。")
        }
    }

    private func rows(_ races: [RunningRace], now: Date) -> some View {
        ForEach(races) { race in
            Button { editing = race } label: {
                RaceRow(race: race, now: now)
            }
            .buttonStyle(.plain)
            .accessibilityHint("編輯賽事")
            .swipeActions(allowsFullSwipe: false) {
                Button(role: .destructive) { deleting = race } label: { Label("刪除", systemImage: "trash") }
            }
        }
    }
}

private struct RaceEditor: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var race: RunningRace
    let isNew: Bool

    var body: some View {
        NavigationStack {
            Form {
                TextField("賽事名稱，例如國道馬拉松", text: $race.name)
                DatePicker("比賽日期", selection: Binding(
                    get: { Plan.date(forKey: race.day) ?? Date() },
                    set: { race.day = Plan.key($0) }
                ), displayedComponents: .date)
                Picker("組別", selection: $race.distance) {
                    ForEach(RunningRace.Distance.allCases, id: \.self) { distance in
                        Text(distance.rawValue).tag(distance)
                    }
                }
                LabeledContent("距離比賽", value: race.countdown(from: Date()))
                Section("目標完賽時間") {
                    Toggle("設定時間", isOn: Binding(
                        get: { race.goalMinutes != nil },
                        set: { race.goalMinutes = $0 ? 120 : nil }
                    ))
                    if let minutes = race.goalMinutes {
                        Picker("小時", selection: Binding(
                            get: { (race.goalMinutes ?? 0) / 60 },
                            set: { race.goalMinutes = max(1, $0 * 60 + minutes % 60) }
                        )) {
                            ForEach(0..<24, id: \.self) { Text("\($0) 小時").tag($0) }
                        }
                        Picker("分鐘", selection: Binding(
                            get: { (race.goalMinutes ?? 0) % 60 },
                            set: { race.goalMinutes = max(1, minutes / 60 * 60 + $0) }
                        )) {
                            ForEach(0..<60, id: \.self) { Text("\($0) 分").tag($0) }
                        }
                        if let pace = race.targetPace {
                            LabeledContent("平均配速", value: pace)
                            DisclosureGroup("每 5 公里累計時間") {
                                ForEach(race.splits, id: \.label) { split in
                                    LabeledContent(split.label, value: split.time).monospacedDigit()
                                }
                            }
                        }
                    }
                }
                Section("賽前準備 · 勾選後請儲存") {
                    ForEach(RunningRace.gear, id: \.self) { item in
                        Button {
                            var packed = race.packed ?? []
                            if !packed.insert(item).inserted { packed.remove(item) }
                            race.packed = packed
                        } label: {
                            Label(item, systemImage: race.packed?.contains(item) == true ? "checkmark.circle.fill" : "circle")
                        }
                    }
                }
            }
            .vitaPage()
            .navigationTitle(isNew ? "新增賽事" : "編輯賽事")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        race.name = race.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        if store.update(reloadWidgets: true, { $0.saveRace(race) }) { dismiss() }
                    }.disabled(!race.isValid)
                }
            }
        }
    }
}
