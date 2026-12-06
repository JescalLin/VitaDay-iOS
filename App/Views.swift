import SwiftUI
import UniformTypeIdentifiers

extension Color {
    static let ritualGreen = Color(red: 0.20, green: 0.40, blue: 0.31)
    static let ritualMint = Color(red: 0.77, green: 0.88, blue: 0.70)
}
private let weekdays = ["一","二","三","四","五","六","日"]
private let times = ["起床後","早餐後","午餐後","晚餐後","睡前","其他"]
private extension WorkoutSport {
    var symbol: String {
        switch self {
        case .running: "figure.run"
        case .trailRunning: "figure.run.circle"
        case .cycling: "figure.outdoor.cycle"
        case .swimming: "figure.pool.swim"
        case .strength: "dumbbell.fill"
        case .walking: "figure.walk"
        case .hiking: "figure.hiking"
        case .yoga: "figure.yoga"
        case .rest: "cup.and.saucer.fill"
        case .other: "figure.mixed.cardio"
        }
    }
}

private struct WorkoutIcons: View {
    let sports: [WorkoutSport]
    var vertical = false

    var body: some View {
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 3)) : AnyLayout(HStackLayout(spacing: 3))
        layout {
            ForEach(sports.prefix(2), id: \.self) { sport in
                Image(systemName: sport.symbol)
            }
        }
        .accessibilityHidden(true)
    }
}
struct RitualCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View { content.padding(18).frame(maxWidth: .infinity, alignment: .leading).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24)) }
}
struct MainView: View {
    let delegate: RitualAppDelegate
    @State private var tab = Tab.today
    @State private var waterStack = UUID()
    @State private var todayStack = UUID()

    private enum Tab: Hashable {
        case today, water, history, plan, settings
    }

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { TodayView() }
                .id(todayStack)
                .tabItem { Label("今日", systemImage: "checkmark.circle") }.tag(Tab.today)
            NavigationStack { HydrationView() }
                .id(waterStack)
                .tabItem { Label("飲水", systemImage: "drop") }.tag(Tab.water)
            NavigationStack { HistoryView() }.tabItem { Label("紀錄", systemImage: "calendar") }.tag(Tab.history)
            NavigationStack { PlanView() }.tabItem { Label("計畫", systemImage: "square.grid.2x2") }.tag(Tab.plan)
            NavigationStack { SettingsView() }.tabItem { Label("我的", systemImage: "person.crop.circle") }.tag(Tab.settings)
        }
        .tint(tab == .water ? .hydrationBlue : .ritualGreen)
        .onReceive(delegate.$destination) { destination in
            if let destination { open(destination) }
        }
    }

    private func open(_ destination: RitualDestination) {
        switch destination {
        case .today:
            todayStack = UUID()
            tab = .today
        case .water:
            waterStack = UUID()
            tab = .water
        }
    }
}
struct TodayView: View {
    @EnvironmentObject var store: Store
    @State private var selectedDate: Date?
    @State private var choosingDate = false

    var body: some View {
        let date = selectedDate ?? Date()
        let r = store.plan.record(date)
        let checkIn = store.plan.workoutCheckIns[r.date]
        let arrangement = store.plan.workoutArrangement(on: date)
        let workout = arrangement.title
        let workoutCompleted = checkIn != nil
        let taken = r.entries.filter {$0.state == "taken"}.count
        let skipped = r.entries.filter {$0.state == "skipped"}.count
        let handled = taken + skipped
        let fraction = r.entries.isEmpty ? 0.0 : Double(handled)/Double(r.entries.count)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                DailyEncouragementView()
                Button {
                    choosingDate = true
                } label: {
                    HStack {
                        Text(Plan.displayDate(date)).monospacedDigit().fontWeight(.semibold)
                        Spacer()
                        Image(systemName: "calendar")
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("選擇打卡日期，\(Plan.displayDate(date))")
                HStack(spacing: 18) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) {
                            WorkoutIcons(sports: arrangement.sports)
                            Text(arrangement.fromCOROS ? "當日安排 · COROS" : "當日安排")
                        }
                        .font(.subheadline).foregroundStyle(Color.ritualMint)
                        Text(workout)
                            .font(.title.bold())
                            .fixedSize(horizontal: false, vertical: true)
                        if arrangement.canCheckIn || workoutCompleted {
                            if let checkIn, checkIn.title != workout {
                                Text("已打卡：\(checkIn.title)").font(.caption)
                            }
                            Button {
                                store.update { $0.setWorkoutCompleted(!workoutCompleted, on: date) }
                            } label: {
                                Label(workoutCompleted ? "已完成 · 取消打卡" : "標記運動完成",
                                      systemImage: workoutCompleted ? "checkmark.circle.fill" : "circle")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                            .tint(.white)
                        }
                        Text("已服用 \(taken) ・略過 \(skipped) ・待處理 \(r.entries.count-handled)").font(.caption)
                    }
                    Spacer(minLength: 0)
                    ZStack {
                        Circle().stroke(.white.opacity(0.18), lineWidth: 9)
                        Circle().trim(from: 0, to: fraction).stroke(Color.ritualMint, style: StrokeStyle(lineWidth: 9, lineCap: .round)).rotationEffect(.degrees(-90))
                        VStack(spacing: 2) { Text("\(handled)/\(r.entries.count)").font(.title2.bold().monospacedDigit()); Text("已處理").font(.caption2) }
                    }.frame(width: 84, height: 84).accessibilityLabel("已處理 \(handled) 項，共 \(r.entries.count) 項")
                }.padding(22).foregroundStyle(.white).background(Color.ritualGreen.gradient, in: RoundedRectangle(cornerRadius: 26))
                COROSTodayCard(date: date)
                TodayWorkoutWeek(date: date, plan: store.plan)
                if r.entries.isEmpty { RitualCard { VStack(alignment: .leading, spacing: 7) { Label("沒有安排的保健品", systemImage: "leaf").font(.headline); Text("到「計畫」新增品項，或匯入預設範本。").font(.subheadline).foregroundStyle(.secondary) } } }
                ForEach(times + Set(r.entries.map{$0.item.time}).subtracting(times).sorted(), id: \.self) { time in
                    let group = r.entries.filter {$0.item.time == time}
                    if !group.isEmpty { RitualCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Label(time, systemImage: time == "睡前" ? "moon.stars" : time == "晚餐後" ? "sunset" : "sun.max").font(.headline)
                            ForEach(group) { e in
                                if e.id != group.first?.id { Divider() }
                                HStack(alignment: .top, spacing: 12) {
                                    Button { store.update { $0.mark(date, id: e.id, state: e.state == "taken" ? "pending" : "taken") } } label: {
                                        Image(systemName: e.state == "taken" ? "checkmark.circle.fill" : e.state == "skipped" ? "minus.circle.fill" : "circle").font(.system(size: 29)).foregroundStyle(e.state == "pending" ? Color.secondary : Color.ritualGreen)
                                    }.buttonStyle(.plain).accessibilityLabel(e.state == "taken" ? "取消\(e.item.name)打卡" : "打卡\(e.item.name)")
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(e.item.name).font(.headline).strikethrough(e.state == "taken")
                                        Text([e.item.brand,e.item.dose,e.item.category].filter{!$0.isEmpty}.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                                        if !e.item.note.isEmpty { Text(e.item.note).font(.caption2).foregroundStyle(.secondary) }
                                    }
                                    Spacer(minLength: 3)
                                    if e.item.optional || e.state == "skipped" { Button(e.state == "skipped" ? "復原" : "略過") { store.update { $0.mark(date, id: e.id, state: e.state == "skipped" ? "pending" : "skipped") } }.font(.caption).buttonStyle(.borderless) }
                                }
                            }
                        }
                    } }
                }
            }.padding(20)
        }
        .background(Color.ritualGreen.opacity(0.05))
        .navigationTitle("VitaDay")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $choosingDate) {
            RecordDatePicker(date: date) { chosen in
                selectedDate = Calendar.current.isDateInToday(chosen) ? nil : chosen
            }
        }
    }
}

private struct TodayWorkoutWeek: View {
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .headline) private var minimumDayWidth: CGFloat = 44
    @State private var openedDay: WorkoutDay?
    let date: Date
    let plan: Plan

    private let spacing: CGFloat = 4

    private struct WorkoutDay: Identifiable {
        let date: Date
        var id: Date { date }
    }

    var body: some View {
        let rowWidth = minimumDayWidth * CGFloat(weekdays.count) + spacing * CGFloat(weekdays.count - 1)

        ViewThatFits(in: .horizontal) {
            dayButtons(maxDayWidth: .infinity)
                .frame(minWidth: rowWidth)
            ScrollView(.horizontal) {
                dayButtons(maxDayWidth: minimumDayWidth)
            }
            .scrollIndicators(.hidden)
        }
        .sheet(item: $openedDay) { day in
            TodayWorkoutSchedule(date: day.date)
                .presentationDetents([.medium, .large])
        }
    }

    private func dayButtons(maxDayWidth: CGFloat) -> some View {
        let accent = colorScheme == .dark ? Color.ritualMint : Color.ritualGreen

        return HStack(spacing: spacing) {
            ForEach(Plan.weekDates(containing: date), id: \.self) { day in
                let weekday = weekdays[Plan.weekday(day)]
                let arrangement = plan.workoutArrangement(on: day)
                let selected = Calendar.current.isDate(day, inSameDayAs: date)

                Button {
                    openedDay = WorkoutDay(date: day)
                } label: {
                    VStack(spacing: 5) {
                        Text(weekday).font(.headline)
                        WorkoutIcons(sports: arrangement.sports).font(.caption)
                        Text(arrangement.title)
                            .font(.caption2)
                            .lineLimit(2, reservesSpace: true)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 3)
                    .padding(.vertical, 8)
                    .frame(minWidth: minimumDayWidth, idealWidth: minimumDayWidth, maxWidth: maxDayWidth)
                    .foregroundStyle(selected ? accent : .primary)
                    .background(selected ? accent.opacity(0.16) : Color.secondary.opacity(0.07),
                                in: RoundedRectangle(cornerRadius: 13))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("星期\(weekday)，\(arrangement.title)")
                .accessibilityHint("查看完整課表")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

private struct TodayWorkoutSchedule: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let date: Date

    var body: some View {
        let key = Plan.key(date)
        let weekday = weekdays[Plan.weekday(date)]
        let workouts = store.plan.corosTraining.scheduled.filter { $0.date == key }

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(Plan.displayDate(key))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)

                    if workouts.isEmpty {
                        let arrangement = store.plan.workoutArrangement(on: date)
                        RitualCard {
                            Label(arrangement.title, systemImage: (arrangement.sports.first ?? .other).symbol)
                                .font(.title3.weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } else {
                        ForEach(workouts) { workout in
                            RitualCard {
                                COROSWorkoutRow(workout: workout, scheduled: true, showDate: false)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .background(Color.ritualGreen.opacity(0.05))
            .navigationTitle("星期\(weekday)課表")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

struct RecordDatePicker: View {
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    let onSelect: (Date) -> Void

    init(date: Date, onSelect: @escaping (Date) -> Void) {
        _date = State(initialValue: date)
        self.onSelect = onSelect
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(Plan.displayDate(date)).font(.headline.monospacedDigit())
                    DatePicker("紀錄日期", selection: $date, in: ...Date(), displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .labelsHidden()
                        .environment(\.locale, Locale(identifier: "zh_TW"))
                        .environment(\.calendar, Calendar(identifier: .gregorian))
                }
                Button("回到今天") {
                    onSelect(Date())
                    dismiss()
                }
            }
            .navigationTitle("選擇日期")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("確認") {
                        onSelect(date)
                        dismiss()
                    }
                }
            }
        }
    }
}

struct PlanView: View {
    @EnvironmentObject var store: Store
    @State private var editing: Supplement?
    @State private var category = ""
    @State private var showCategory = false
    @State private var showTemplate = false
    @State private var workoutDay: WorkoutDay?

    private struct WorkoutDay: Identifiable {
        let index: Int
        var id: Int { index }
    }

    var body: some View {
        List {
            Section {
                ForEach(Plan.weekDates(containing: Date()), id: \.self) { date in
                    let index = Plan.weekday(date)
                    let arrangement = store.plan.workoutArrangement(on: date, useRecordedLocal: false)
                    Button {
                        workoutDay = WorkoutDay(index: index)
                    } label: {
                        WeeklyWorkoutRow(weekday: "星期\(weekdays[index])", arrangement: arrangement)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("編輯星期\(weekdays[index])的本機安排")
                }
            } header: {
                Text("每週運動")
            } footer: {
                Text("優先顯示 COROS 課表。\n點選星期可編輯本機備用安排。")
            }
            if !store.plan.templateImported && store.plan.supplements.isEmpty && store.plan.records.isEmpty { Section { Button("匯入原本的八種保健品與運動範本") { showTemplate = true } } }
            Section("自訂分類") {
                Button {
                    category = ""
                    showCategory = true
                } label: {
                    Label("新增自訂分類", systemImage: "folder.badge.plus")
                }
                NavigationLink {
                    CustomCategoriesView()
                } label: {
                    Label("管理自訂分類", systemImage: "folder")
                }
            }
            ForEach(store.plan.categories, id: \.self) { cat in
                Section(cat) {
                    ForEach(store.plan.supplements.filter{$0.category == cat}) { s in
                        Button { editing = s } label: { HStack { VStack(alignment: .leading, spacing: 4) { Text(s.name).font(.headline).foregroundStyle(.primary); Text("\(s.dose) · \(s.time)").font(.caption).foregroundStyle(.secondary) }; Spacer(); Text(s.enabled ? "啟用" : "停用").font(.caption).foregroundStyle(s.enabled ? Color.ritualGreen : .secondary); Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary) } }.buttonStyle(.plain)
                        .swipeActions { Button("刪除", role: .destructive) { store.update { p in p.supplements.removeAll{$0.id == s.id}; p.refreshToday() } } }
                    }
                    Button { editing = Supplement(category: cat) } label: { Label("新增保健品", systemImage: "plus") }
                }
            }
        }
        .navigationTitle("我的計畫")
        .toolbar {
            Button {
                guard let firstCategory = store.plan.categories.first else { return }
                var item = Supplement()
                if !store.plan.categories.contains(item.category) { item.category = firstCategory }
                editing = item
            } label: {
                Image(systemName: "plus.circle.fill")
            }
            .accessibilityLabel("新增保健品")
            .disabled(store.plan.categories.isEmpty)
        }
        .sheet(item: $editing) { item in EditSupplement(item: item) }
        .sheet(item: $workoutDay) { day in
            EditWeeklyWorkout(day: day.index, initialName: store.plan.workouts[day.index])
        }
        .alert("新增分類", isPresented: $showCategory) { TextField("名稱", text: $category); Button("取消", role: .cancel) {}; Button("新增") { let c = category.trimmingCharacters(in: .whitespacesAndNewlines); if !c.isEmpty { store.update { if !$0.categories.contains(c) { $0.categories.append(c) } } } } }
        .confirmationDialog("匯入會取代目前的空白運動排程", isPresented: $showTemplate) { Button("匯入範本") { store.loadTemplate() }; Button("取消", role: .cancel) {} }
    }
}

private struct WeeklyWorkoutRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 28
    let weekday: String
    let arrangement: WorkoutArrangement

    var body: some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))

        HStack(alignment: .top, spacing: 10) {
            WorkoutIcons(sports: arrangement.sports, vertical: true)
                .frame(width: iconWidth)
                .foregroundStyle(colorScheme == .dark ? Color.ritualMint : Color.ritualGreen)

            layout {
                Text(weekday)
                    .fontWeight(.semibold)
                    .fixedSize(horizontal: !stacked, vertical: true)

                VStack(alignment: stacked ? .leading : .trailing, spacing: 3) {
                    Text(arrangement.title)
                        .multilineTextAlignment(stacked ? .leading : .trailing)
                        .fixedSize(horizontal: false, vertical: true)
                    if arrangement.fromCOROS {
                        Text("COROS")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: stacked ? .leading : .trailing)
            }

            Image(systemName: "pencil")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .font(.body)
        .foregroundStyle(.primary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

private struct EditWeeklyWorkout: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var name: String
    let day: Int

    init(day: Int, initialName: String) {
        self.day = day
        _name = State(initialValue: initialName)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("運動名稱", text: $name)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit { focused = false }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("星期\(weekdays[day])的本機安排")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        if store.update({ plan in
                            plan.workouts[day] = name.trimmingCharacters(in: .whitespacesAndNewlines)
                            plan.refreshToday()
                        }) { dismiss() }
                    }
                }
            }
        }
    }
}

private struct CustomCategoriesView: View {
    @EnvironmentObject private var store: Store
    @State private var deletion: CategoryDeletion?

    private struct CategoryDeletion: Identifiable {
        let name: String
        var id: String { name }
    }

    var body: some View {
        List {
            if store.plan.customCategories.isEmpty {
                ContentUnavailableView("尚無自訂分類", systemImage: "folder")
            }
            ForEach(store.plan.customCategories, id: \.self) { category in
                HStack {
                    Text(category)
                    Spacer()
                    Button(role: .destructive) {
                        deletion = CategoryDeletion(name: category)
                    } label: {
                        Label("刪除", systemImage: "trash")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("刪除 \(category) 分類")
                }
            }
        }
        .navigationTitle("管理自訂分類")
        .sheet(item: $deletion) { category in
            DeleteCategoryView(category: category.name)
        }
    }
}

private struct DeleteCategoryView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var destination: String?
    let category: String

    var body: some View {
        let count = store.plan.supplements.filter { $0.category == category }.count
        let destinations = store.plan.categoryDestinations(excluding: category)
        let canDelete = count == 0 || destination.map { destinations.contains($0) } == true

        NavigationStack {
            Form {
                Section {
                    LabeledContent("分類", value: category)
                    LabeledContent("保健品", value: "\(count) 項")
                }
                if count > 0 {
                    Section {
                        Picker("移至分類", selection: $destination) {
                            Text("選擇分類").tag(nil as String?)
                            ForEach(destinations, id: \.self) { name in
                                Text(name).tag(Optional(name))
                            }
                        }
                    } footer: {
                        Text("刪除後，這些保健品會移到你選的分類。")
                    }
                }
            }
            .navigationTitle("刪除自訂分類")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("刪除", role: .destructive) {
                        if store.update({ try $0.removeCustomCategory(category, movingTo: destination) }) {
                            dismiss()
                        }
                    }
                    .disabled(!canDelete)
                }
            }
        }
    }
}

struct EditSupplement: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var item: Supplement
    var body: some View {
        NavigationStack { Form {
            Section("基本資訊") { TextField("名稱", text: $item.name); TextField("品牌", text: $item.brand); TextField("單次劑量", text: $item.dose); Picker("分類", selection: $item.category) { ForEach(store.plan.categories,id: \.self) { Text($0).tag($0) } } }
            Section("服用排程") { Picker("服用時段", selection: $item.time) { ForEach(times,id: \.self) { Text($0).tag($0) } }; HStack(spacing: 4) { ForEach(0..<7) { i in Button { if item.days.contains(i) { item.days.removeAll{$0 == i} } else { item.days.append(i); item.days.sort() } } label: { Text(weekdays[i]).font(.subheadline.bold()).frame(maxWidth: .infinity).padding(.vertical,10).foregroundStyle(item.days.contains(i) ? .white : .primary).background(item.days.contains(i) ? Color.ritualGreen : Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 10)) }.buttonStyle(.plain).accessibilityAddTraits(item.days.contains(i) ? [.isSelected] : []) } }; Toggle("選擇性補充（可略過）", isOn: $item.optional); Toggle("啟用", isOn: $item.enabled) }
            Section("備註") { TextField("注意事項", text: $item.note, axis: .vertical).lineLimit(3...8) }
        }.navigationTitle("保健品設定").toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }; ToolbarItem(placement: .confirmationAction) { Button("儲存") { item.name = item.name.trimmingCharacters(in: .whitespacesAndNewlines); if store.update({ p in if let i = p.supplements.firstIndex(where: {$0.id == item.id}) { p.supplements[i] = item } else { p.supplements.append(item) }; p.refreshToday() }) { dismiss() } }.disabled(item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || item.days.isEmpty) } } }
    }
}
struct ExportFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText] }
    var data: Data
    init(data: Data = Data()) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
struct SettingsView: View {
    @EnvironmentObject var store: Store
    @State private var exporting = false
    @State private var importing = false
    @State private var pendingImport: Plan?
    @State private var showImport = false
    @State private var doc = ExportFile()
    @State private var type = UTType.json
    var body: some View {
        List {
            Section {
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
            Section {
                NavigationLink {
                    HealthReportsView()
                } label: {
                    Label("健康報告", systemImage: "heart.text.square")
                }
                NavigationLink {
                    InBodyReportsView()
                } label: {
                    Label("InBody", systemImage: "figure.stand")
                }
                NavigationLink {
                    COROSTrainingView()
                } label: {
                    Label("COROS 訓練", systemImage: "figure.run")
                }
            }
            Section("本機資料") {
                NavigationLink {
                    AutomaticBackupsView()
                } label: {
                    Label("自動 JSON 備份", systemImage: "clock.arrow.circlepath")
                }
                Button { do { doc = ExportFile(data: try store.exportJSON()); type = .json; exporting = true } catch { store.error = error.localizedDescription } } label: { Label("匯出完整 JSON 備份", systemImage: "square.and.arrow.up") }
                Button { doc = ExportFile(data: Data(store.plan.csv().utf8)); type = .commaSeparatedText; exporting = true } label: { Label("匯出用藥 CSV 紀錄", systemImage: "tablecells") }
                Button { importing = true } label: { Label("匯入 JSON 備份", systemImage: "square.and.arrow.down") }
                Text("完整 JSON 備份包含計畫、打卡、提醒設定、健康報告、InBody 與身高體重紀錄。").font(.footnote).foregroundStyle(.secondary)
            }
            Section("關於") {
                Text("VitaDay")
                if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                    LabeledContent("版本", value: version)
                }
                LabeledContent("作者", value: "Jescal Lin 與 GPT-6.2")
                Text("本工具僅用於個人紀錄，內建範本不是醫療處方。").font(.footnote).foregroundStyle(.secondary)
            }
        }.navigationTitle("我的")
        .fileExporter(isPresented: $exporting, document: doc, contentType: type, defaultFilename: "VitaDay-\(Plan.key(Date()))") { result in if case .failure(let error) = result { store.error = error.localizedDescription } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do { let url = try result.get(); let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }; pendingImport = try PlanRepository.decode(Data(contentsOf: url)); showImport = true } catch { store.error = "匯入失敗：\(error.localizedDescription)" }
        }
        .confirmationDialog("匯入會取代本機現有計畫與紀錄", isPresented: $showImport) { Button("確認取代", role: .destructive) { if let p = pendingImport { store.replacePlan(with: p) }; pendingImport = nil }; Button("取消", role: .cancel) { pendingImport = nil } }
    }
}
