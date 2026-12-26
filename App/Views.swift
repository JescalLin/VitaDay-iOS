import SwiftUI
import UniformTypeIdentifiers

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
    var body: some View { content.padding(18).frame(maxWidth: .infinity, alignment: .leading).modifier(VitaSurface()) }
}
struct MainView: View {
    let delegate: RitualAppDelegate
    @State private var tab = Tab.today
    @State private var waterStack = UUID()
    @State private var planPath: [RitualDestination] = []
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
            NavigationStack(path: $planPath) {
                PlanView().navigationDestination(for: RitualDestination.self) { route in
                    switch route {
                    case .races: RaceListView()
                    case .challenge: ChallengeView()
                    case .mileage: MileageGoalView()
                    case .health: COROSHealthView()
                    default: EmptyView()
                    }
                }
            }.tabItem { Label("計畫", systemImage: "square.grid.2x2") }.tag(Tab.plan)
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
        case .races, .challenge, .mileage, .health:
            planPath = [destination]
            tab = .plan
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
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    HStack {
                        Button { choosingDate = true } label: {
                            HStack(spacing: 7) {
                                Text(date.formatted(.dateTime.locale(Locale(identifier: "zh_Hant_TW")).month().day().weekday(.wide)))
                                    .font(.title3.bold())
                                Image(systemName: "chevron.down").font(.caption.bold())
                            }.frame(minHeight: 44)
                        }.buttonStyle(.plain)
                        .accessibilityLabel("選擇打卡日期，\(Plan.displayDate(date))")
                        Spacer()
                        if selectedDate != nil {
                            Button("今天") { selectedDate = nil }.buttonStyle(.bordered)
                        } else {
                            Button { choosingDate = true } label: {
                                Image(systemName: "calendar").frame(width: 44, height: 44)
                            }.accessibilityLabel("開啟日曆")
                        }
                    }
                    TodayHero(date: date)
                    TodayProgress(date: date, scroll: proxy, record: r)
                    if Calendar.current.isDateInToday(date) { RaceCountdownCard() }
                    if store.corosConnected || !store.plan.corosHealth.days.isEmpty {
                        COROSHealthCard(date: date)
                    }
                    ChallengeCard(date: date).id(DailyAnchor.challenge)
                    supplementSection(r, date: date).id(DailyAnchor.medicine)
                    Text("本週訓練").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                    TodayWorkoutWeek(date: date, plan: store.plan)
                    Text("圓點代表已打卡 · 點日期查看課表").font(.caption).foregroundStyle(.secondary)
                    COROSTodayCard(date: date)
                    RitualCard { DailyEncouragementView() }
                }
                .padding(.horizontal, 18).padding(.bottom, 28)
                .frame(maxWidth: 660).frame(maxWidth: .infinity)
            }
        }
        .background { VitaBackdrop() }
        .navigationTitle("VitaDay")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $choosingDate) {
            RecordDatePicker(date: date) { chosen in
                selectedDate = Calendar.current.isDateInToday(chosen) ? nil : chosen
            }
        }
    }

    private func supplementSection(_ r: DailyRecord, date: Date) -> some View {
        let taken = r.entries.filter { $0.state == "taken" }.count
        let skipped = r.entries.filter { $0.state == "skipped" }.count
        return VStack(alignment: .leading, spacing: 12) {
            Text("保健品與用藥").font(.title3.bold()).accessibilityAddTraits(.isHeader)
            if !r.entries.isEmpty {
                Text("已服用 \(taken) · 略過 \(skipped) · 待處理 \(r.entries.count - taken - skipped)")
                    .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
            }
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
                                        Image(systemName: e.state == "taken" ? "checkmark.circle.fill" : e.state == "skipped" ? "minus.circle.fill" : "circle").font(.system(size: 25)).frame(width: 44, height: 44).foregroundStyle(e.state == "pending" ? Color.secondary : Color.ritualGreen)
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
        }
    }
}

private struct TodayWorkoutWeek: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var openedDay: WorkoutDay?
    let date: Date
    let plan: Plan

    private struct WorkoutDay: Identifiable {
        let date: Date
        var id: Date { date }
    }

    var body: some View {
        let accent = colorScheme == .dark ? Color.ritualMint : Color.ritualGreen

        HStack(spacing: 4) {
            ForEach(Plan.weekDates(containing: date), id: \.self) { day in
                let weekday = weekdays[Plan.weekday(day)]
                let arrangement = plan.workoutArrangement(on: day)
                let selected = Calendar.current.isDate(day, inSameDayAs: date)

                Button {
                    openedDay = WorkoutDay(date: day)
                } label: {
                    VStack(spacing: 5) {
                        Text(weekday)
                            .font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.6)
                        Text(day, format: .dateTime.day())
                            .font(.headline.monospacedDigit())
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                        if !dynamicTypeSize.isAccessibilitySize {
                            Image(systemName: (arrangement.sports.first ?? .other).symbol)
                                .font(.caption)
                        }
                        Circle().fill(plan.workoutCheckIns[Plan.key(day)] != nil ? accent : Color.clear)
                            .frame(width: 5, height: 5)
                    }
                    .padding(.horizontal, 2)
                    .padding(.vertical, 8)
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(selected ? accent : .primary)
                    .background(selected ? accent.opacity(0.16) : Color.secondary.opacity(0.07),
                                in: RoundedRectangle(cornerRadius: 13))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("星期\(weekday)，\(arrangement.title)")
                .accessibilityValue(plan.workoutCheckIns[Plan.key(day)] != nil ? "已打卡" : "")
                .accessibilityHint("查看完整課表")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .sheet(item: $openedDay) { day in
            TodayWorkoutSchedule(date: day.date)
                .presentationDetents([.medium, .large])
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
            .background { VitaBackdrop() }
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
                NavigationLink(value: RitualDestination.mileage) {
                    VitaMenuRow(title: "跑量與每週目標", detail: "COROS 距離與運動月曆", symbol: "chart.bar.fill", tint: .ritualGreen)
                }
                NavigationLink { StridePaceView() } label: {
                    VitaMenuRow(title: "跑力與配速", detail: "COROS 實績、VDOT 與跑力 v4 估算", symbol: "speedometer", tint: .orange)
                }
                NavigationLink { StrideVideoView() } label: {
                    VitaMenuRow(title: "影片跟練", detail: "YouTube 課程、排課與打卡", symbol: "play.rectangle.fill", tint: .vitaCoral)
                }
                NavigationLink(value: RitualDestination.races) {
                    VitaMenuRow(title: "賽事倒數", detail: "完賽目標、分段配速與裝備", symbol: "flag.checkered", tint: .vitaCoral)
                }
                NavigationLink(value: RitualDestination.challenge) {
                    VitaMenuRow(title: "星航 66", detail: "每日冒險、星圖與收藏卡", symbol: "sparkles", tint: .vitaPurple)
                }
            }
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
        .vitaPage()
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
            Section("服用排程") { Picker("服用時段", selection: $item.time) { ForEach(times,id: \.self) { Text($0).tag($0) } }; HStack(spacing: 4) { ForEach(0..<7) { i in Button { if item.days.contains(i) { item.days.removeAll{$0 == i} } else { item.days.append(i); item.days.sort() } } label: { Text(weekdays[i]).font(.subheadline.bold()).frame(maxWidth: .infinity).padding(.vertical,10).foregroundStyle(item.days.contains(i) ? .white : .primary).background(item.days.contains(i) ? Color.vitaPine : Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 10)) }.buttonStyle(.plain).accessibilityAddTraits(item.days.contains(i) ? [.isSelected] : []) } }; Toggle("選擇性補充（可略過）", isOn: $item.optional); Toggle("啟用", isOn: $item.enabled) }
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
    @EnvironmentObject private var session: VitaSession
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
                NavigationLink { VitaAccountsView() } label: {
                    VitaMenuRow(title: "帳號與權限", detail: session.initial ? "管理者 · 建議更新初始密碼" : session.name,
                                symbol: "person.2.fill", tint: .ritualGreen)
                }
                Button("登出", role: .destructive) { session.signOut() }
            }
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
                    VitaMenuRow(title: "健康報告", detail: "年度檢查與參考值", symbol: "heart.text.square.fill", tint: .ritualGreen)
                }
                NavigationLink {
                    InBodyReportsView()
                } label: {
                    VitaMenuRow(title: "InBody", detail: "身體組成與量測比較", symbol: "figure.stand", tint: .vitaPurple)
                }
                NavigationLink {
                    COROSTrainingView()
                } label: {
                    VitaMenuRow(title: "COROS 訓練", detail: store.corosConnected ? "已連結 · 查看最近同步" : "連結帳號與課表", symbol: "figure.run", tint: .vitaCoral)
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
                Text("完整備份包含用藥、飲水、賽事、挑戰與 COROS、健檢及 InBody 等個人資料，請妥善保管。").font(.footnote).foregroundStyle(.secondary)
            }
            Section("關於") {
                Text("VitaDay")
                NavigationLink {
                    VitaDayVersionView()
                } label: {
                    LabeledContent("版本", value: VitaDayVersionView.displayVersion)
                }
                LabeledContent("作者", value: "Jescal Lin 與 GPT-6.2")
                Text("本工具僅用於個人紀錄，內建範本不是醫療處方。").font(.footnote).foregroundStyle(.secondary)
            }
        }.vitaPage().navigationTitle("我的")
        .fileExporter(isPresented: $exporting, document: doc, contentType: type, defaultFilename: "VitaDay-\(Plan.key(Date()))") { result in if case .failure(let error) = result { store.error = error.localizedDescription } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do { let url = try result.get(); let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }; pendingImport = try PlanRepository.decode(Data(contentsOf: url)); showImport = true } catch { store.error = "匯入失敗：\(error.localizedDescription)" }
        }
        .confirmationDialog("匯入會取代本機現有計畫與紀錄", isPresented: $showImport) { Button("確認取代", role: .destructive) { if let p = pendingImport { store.replacePlan(with: p) }; pendingImport = nil }; Button("取消", role: .cancel) { pendingImport = nil } }
    }
}

private struct VitaDayVersionView: View {
    static var displayVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        return "\(version)（\(build)）"
    }

    var body: some View {
        List {
            Section {
                LabeledContent("VitaDay", value: Self.displayVersion)
            }
            Section("第 19 版 · 2026 年 12 月 26 日") {
                Label("從 COROS 完跑紀錄選取實績，估算跑力與五種配速。", systemImage: "speedometer")
                Label("影片跟練支援管理者排課、YouTube 連結與打卡。", systemImage: "play.rectangle.fill")
                Label("App 內登入，可新增家人、每週排課及查看各自打卡。", systemImage: "house.fill")
            }
            Section("第 18 版 · 2026 年 12 月 26 日") {
                Label("星航 66 自動安排每日任務，支援計時、換題和心得。", systemImage: "sparkles")
                Label("探索六座星島，累積經驗值、連勝和 66 張收藏卡。", systemImage: "star.fill")
                Label("首頁與小工具同步任務，歷次挑戰與打卡紀錄保留。", systemImage: "clock.arrow.circlepath")
            }
            Section("第 17 版 · 2026 年 12 月 26 日") {
                Label("從飲水頁執行水分同步，已安裝的捷徑可繼續使用。", systemImage: "drop.fill")
                Label("修正名稱空格造成的捷徑啟動錯誤。", systemImage: "checkmark.circle")
                Label("健康報告集中在「我的」，原有資料完整保留。", systemImage: "heart.text.square")
            }
            Section("第 16 版") {
                Text("加入 Apple 健康水分寫入與重試功能，保留捷徑同步。")
            }
            Section("第 15 版") {
                Text("更新今日首頁、健康趨勢、運動課表與主畫面小工具。")
            }
        }
        .vitaPage()
        .navigationTitle("版本與更新紀錄")
    }
}
