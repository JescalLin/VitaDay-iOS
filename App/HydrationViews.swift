import SwiftUI

struct HydrationView: View {
    @EnvironmentObject private var store: Store
    @State private var selectedDate: Date?
    @State private var choosingDate = false

    init(initialDate: Date? = nil) {
        _selectedDate = State(initialValue: initialDate.flatMap { Calendar.current.isDateInToday($0) ? nil : $0 })
    }

    var body: some View {
        let date = selectedDate ?? Date()
        let hydration = store.plan.hydration
        let today = Calendar.current.isDateInToday(date)
        let entries = hydration.entries(on: date).reversed()
        let total = hydration.total(on: date)

        List {
            VStack(alignment: .leading, spacing: 8) {
                Label(today ? "今日飲水總量" : "當日飲水總量", systemImage: "drop.fill")
                    .font(.subheadline.weight(.semibold))
                Text("\(total) mL")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold).monospacedDigit())
                if today {
                    ProgressView(value: Double(min(total, hydration.dailyGoal)), total: Double(hydration.dailyGoal))
                        .tint(.white)
                    Text(total >= hydration.dailyGoal ? "已達成每日目標 · \(hydration.dailyGoal) mL" : "目標 \(hydration.dailyGoal) mL · 還差 \(hydration.dailyGoal - total) mL")
                        .font(.subheadline.weight(.medium))
                }
            }
            .foregroundStyle(.white)
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { VitaLandscape(water: true) }
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)

            Section {
                Button {
                    choosingDate = true
                } label: {
                    HStack {
                        Label("紀錄日期", systemImage: "calendar")
                        Spacer()
                        Text(Plan.displayDate(date)).monospacedDigit()
                    }
                }
                if !today {
                    Button("回到今天") { selectedDate = nil }
                }
            }

            if today {
                Section("快速打卡") {
                    ForEach(hydration.presets) { preset in
                        Button {
                            store.update { plan in
                                guard plan.hydration.log(presetID: preset.id) else {
                                    throw PlanRepositoryError.changedDrink
                                }
                            }
                        } label: {
                            HStack {
                                VitaGlyph(symbol: preset.displayIcon.symbol, tint: .hydrationBlue)
                                Text(preset.name).font(.headline)
                                Spacer()
                                Text("+\(preset.milliliters) mL").monospacedDigit()
                            }
                        }
                    }
                    if hydration.presets.isEmpty {
                        Text("先新增一項飲品，就能在這裡打卡。").foregroundStyle(.secondary)
                    }
                }
            }

            Section("飲水紀錄") {
                if entries.isEmpty {
                    Text("這天還沒有飲水紀錄。").foregroundStyle(.secondary)
                }
                ForEach(entries) { entry in
                    HStack {
                        Image(systemName: entry.displayIcon.symbol)
                            .foregroundStyle(Color.hydrationBlue)
                            .frame(width: 24)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(entry.name)
                            Text(entry.time, style: .time).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(entry.milliliters) mL").monospacedDigit()
                    }
                    .swipeActions {
                        Button("刪除", role: .destructive) {
                            store.removeDrink(id: entry.id, on: date)
                        }
                    }
                }
            }

            Section {
                NavigationLink {
                    DrinkPresetsView()
                } label: {
                    Label("飲品與容量", systemImage: "cup.and.saucer")
                }
                NavigationLink {
                    ReminderSettingsView(center: store.reminders)
                } label: {
                    Label("提醒設定", systemImage: "bell")
                }
            }
#if VITADAY_HEALTHKIT
            HealthWaterSection(sync: store.healthWater)
#else
            Section { HealthWaterShortcutLink() }
#endif
        }
        .scrollContentBackground(.hidden)
        .background { VitaBackdrop(tint: .hydrationBlue) }
        .navigationTitle("飲水")
        .sheet(isPresented: $choosingDate) {
            RecordDatePicker(date: date) { chosen in
                selectedDate = Calendar.current.isDateInToday(chosen) ? nil : chosen
            }
        }
    }
}

private struct DrinkPresetsView: View {
    @EnvironmentObject private var store: Store
    @State private var editing: DrinkPreset?
    @State private var editingGoal = false
    @State private var goal = ""

    var body: some View {
        List {
            Section {
                Button {
                    goal = String(store.plan.hydration.dailyGoal)
                    editingGoal = true
                } label: {
                    LabeledContent("每日飲水目標", value: "\(store.plan.hydration.dailyGoal) mL")
                }
            }
            Section {
                ForEach(store.plan.hydration.presets) { preset in
                    Button {
                        editing = preset
                    } label: {
                        HStack {
                            VitaGlyph(symbol: preset.displayIcon.symbol, tint: .hydrationBlue)
                                Text(preset.name).font(.headline)
                            Spacer()
                            Text("\(preset.milliliters) mL").monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }
                .onMove { source, destination in
                    store.update { $0.hydration.presets.move(fromOffsets: source, toOffset: destination) }
                }
                .onDelete { offsets in
                    let ids = Set(offsets.map { store.plan.hydration.presets[$0].id })
                    store.update { $0.hydration.presets.removeAll { ids.contains($0.id) } }
                }
            } footer: {
                Text("主畫面小工具會優先顯示排在前面的飲品。")
            }

            Button {
                editing = DrinkPreset(name: "", milliliters: 250)
            } label: {
                Label("新增飲品", systemImage: "plus")
            }
        }
        .alert("每日飲水目標", isPresented: $editingGoal) {
            TextField("毫升", text: $goal).keyboardType(.numberPad)
            Button("取消", role: .cancel) {}
            Button("儲存") {
                guard let value = Int(goal.trimmingCharacters(in: .whitespacesAndNewlines)),
                      Hydration.goalRange.contains(value) else {
                    store.error = "請輸入 1 到 20,000 毫升。"
                    return
                }
                store.update { $0.hydration.dailyGoal = value }
            }
        }
        .navigationTitle("飲品與容量")
        .toolbar { EditButton() }
        .sheet(item: $editing) { preset in
            EditDrinkPreset(preset: preset)
        }
    }
}

private struct EditDrinkPreset: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var volume: String
    @State private var icon: DrinkIcon?
    private let id: UUID

    init(preset: DrinkPreset) {
        id = preset.id
        _name = State(initialValue: preset.name)
        _volume = State(initialValue: String(preset.milliliters))
        _icon = State(initialValue: preset.icon)
    }

    var body: some View {
        let preset = DrinkPreset(id: id, name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                 milliliters: Int(volume) ?? 0, icon: icon)
        NavigationStack {
            Form {
                TextField("飲品名稱", text: $name)
                HStack {
                    TextField("容量（mL）", text: $volume).keyboardType(.numberPad)
                    Text("mL").foregroundStyle(.secondary)
                }
                Picker(selection: $icon) {
                    Label("依飲品名稱", systemImage: DrinkIcon.suggested(for: preset.name).symbol)
                        .tag(nil as DrinkIcon?)
                    ForEach(DrinkIcon.allCases, id: \.self) { choice in
                        Label(choice.title, systemImage: choice.symbol).tag(Optional(choice))
                    }
                } label: {
                    Label("圖示", systemImage: preset.displayIcon.symbol)
                }
            }
            .navigationTitle("編輯飲品")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        if store.update({ plan in
                            if let index = plan.hydration.presets.firstIndex(where: { $0.id == id }) {
                                plan.hydration.presets[index] = preset
                            } else {
                                plan.hydration.presets.append(preset)
                            }
                        }) { dismiss() }
                    }
                    .disabled(!preset.isValid)
                }
            }
            .tint(.hydrationBlue)
        }
    }
}
