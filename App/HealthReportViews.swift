import SwiftUI

struct HealthReportsView: View {
    @EnvironmentObject private var store: Store
    @State private var selectedYear: Int?
    @State private var comparisonYear: Int?
    @State private var addingItem = false

    var body: some View {
        let reports = store.plan.healthReports
        let thisYear = Calendar(identifier: .gregorian).component(.year, from: Date())
        let savedYears = reports.results.keys.sorted(by: >)
        let year = selectedYear ?? savedYears.first ?? thisYear
        let others = savedYears.filter { $0 != year }
        let baseline = comparisonYear.flatMap { others.contains($0) ? $0 : nil } ?? others.first { $0 < year }
        let years = Set(1900...thisYear).union(savedYears).sorted(by: >)
        List {
            Section {
                Picker("報告年度", selection: Binding(get: { year }, set: { selectedYear = $0; comparisonYear = nil })) {
                    ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                }
                if !others.isEmpty {
                    Picker("比較年度", selection: Binding(get: { baseline }, set: { comparisonYear = $0 })) {
                        if baseline == nil { Text("選擇年度").tag(nil as Int?) }
                        ForEach(others, id: \.self) { Text(String($0)).tag(Optional($0)) }
                    }
                }
            } footer: {
                Text("選擇年度後，點進分類填寫健檢結果。已填寫的年度可逐項比較。")
            }

            Section("日常量測") {
                NavigationLink {
                    BodyMeasurementsView()
                } label: {
                    Label("身高與體重", systemImage: "scalemass")
                }
                NavigationLink {
                    InBodyReportsView()
                } label: {
                    Label("InBody", systemImage: "figure.stand")
                }
            }
            Section("檢查分類") {
                NavigationLink {
                    ManageHealthReportCategories(reportsKey: \Plan.healthReports)
                } label: {
                    Label("管理分類與排序", systemImage: "line.3.horizontal")
                }
                ForEach(reports.categories, id: \.self) { category in
                    let items = reports.items.filter { $0.category == category }
                    let count = items.filter { reports.results[year]?[$0.id] != nil }.count
                    NavigationLink {
                        MeasurementReportCategoryView(reportsKey: \Plan.healthReports, category: category,
                                                      record: year, baseline: baseline)
                    } label: {
                        LabeledContent(category, value: "\(count)/\(items.count)")
                    }
                }
                Button { addingItem = true } label: { Label("新增自訂項目", systemImage: "plus") }
            }
        }
        .vitaPage()
        .navigationTitle("健康報告")
        .toolbar {
            Button { addingItem = true } label: { Image(systemName: "plus") }
                .accessibilityLabel("新增自訂檢查項目")
        }
        .sheet(isPresented: $addingItem) {
            EditHealthReportItem(reportsKey: \Plan.healthReports, category: HealthReports.standardCategories[0])
        }
    }
}

struct MeasurementReportCategoryView<Catalog: MeasurementReportCatalog>: View {
    @EnvironmentObject private var store: Store
    let reportsKey: WritableKeyPath<Plan, MeasurementReports<Catalog>>
    let category: String
    let record: Catalog.RecordKey
    let baseline: Catalog.RecordKey?
    @State private var editing = false
    @State private var addingItem = false
    @State private var editingItem: HealthReportItem?
    @State private var deletingItem: HealthReportItem?

    init(reportsKey: WritableKeyPath<Plan, MeasurementReports<Catalog>>, category: String,
         record: Catalog.RecordKey, baseline: Catalog.RecordKey?) {
        self.reportsKey = reportsKey
        self.category = category
        self.record = record
        self.baseline = baseline
    }

    var body: some View {
        let reports = store.plan[keyPath: reportsKey]
        let items = reports.items.filter { $0.category == category }
        let values = reports.results[record] ?? [:]
        List {
            Section {
                Button { editing = true } label: {
                    Label("填寫 \(Catalog.displayKey(record)) 結果", systemImage: "square.and.pencil")
                }
            }
            ForEach(items) { item in
                let current = values[item.id]
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.name).font(.headline)
                    if !item.unit.isEmpty { Text(item.unit).font(.caption).foregroundStyle(.secondary) }
                    HealthReportReferenceLabel(item: item, reference: reports.reference(for: item))
                    resultRow(record, value: current, item: item)
                    if let baseline {
                        let previous = reports.results[baseline]?[item.id]
                        resultRow(baseline, value: previous, item: item)
                        if let delta = HealthReports.difference(current, comparedTo: previous) {
                            let unit = item.unit == "%" ? "百分點" : item.unit
                            LabeledContent("差值", value: [delta, unit].filter { !$0.isEmpty }.joined(separator: " "))
                                .font(.footnote)
                        }
                    }
                }
                .monospacedDigit()
                .padding(.vertical, 3)
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    if reports.customItems.contains(where: { $0.id == item.id }) {
                        Button("刪除", role: .destructive) { deletingItem = item }
                    }
                    Button("編輯項目") { editingItem = item }
                        .tint(.ritualGreen)
                }
            }
            Button { addingItem = true } label: { Label("新增自訂項目", systemImage: "plus") }
        }
        .vitaPage()
        .navigationTitle(category)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $editing) {
            EditMeasurementReportResults(reportsKey: reportsKey, record: record, category: category, values: values)
        }
        .sheet(isPresented: $addingItem) {
            EditHealthReportItem(reportsKey: reportsKey, category: category)
        }
        .sheet(item: $editingItem) { item in
            EditHealthReportItem(reportsKey: reportsKey, category: category, item: item,
                                 customReference: reports.referenceOverrides?[item.id])
        }
        .confirmationDialog("刪除檢查項目？", isPresented: Binding(
            get: { deletingItem != nil }, set: { if !$0 { deletingItem = nil } }
        ), titleVisibility: .visible, presenting: deletingItem) { item in
            Button("刪除「\(item.name)」", role: .destructive) {
                store.update(reloadWidgets: false) { $0[keyPath: reportsKey].removeItem(item.id) }
            }
        } message: { _ in
            Text("此項目的參考值與所有紀錄也會一併刪除。")
        }
    }

    private func resultRow(_ key: Catalog.RecordKey, value: String?, item: HealthReportItem) -> some View {
        let outside = store.plan[keyPath: reportsKey].reference(for: item)?.isOutside(value, unit: item.unit) == true
        return LabeledContent(Catalog.displayKey(key)) {
            Text(value ?? "未填寫")
                .foregroundStyle(outside ? Color.red : Color.secondary)
                .accessibilityLabel(outside ? "\(value ?? "")，超出參考範圍" : (value ?? "未填寫"))
        }
    }
}

private struct HealthReportReferenceLabel: View {
    let item: HealthReportItem
    let reference: HealthReportReference?

    var body: some View {
        if let reference {
            Text("參考值 \(reference.label(unit: item.unit))")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

private struct EditMeasurementReportResults<Catalog: MeasurementReportCatalog>: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let reportsKey: WritableKeyPath<Plan, MeasurementReports<Catalog>>
    let record: Catalog.RecordKey
    let category: String
    @State private var original: [String: String]
    @State private var draft: [String: String]
    @State private var referenceItem: HealthReportItem?

    init(reportsKey: WritableKeyPath<Plan, MeasurementReports<Catalog>>, record: Catalog.RecordKey,
         category: String, values: [String: String]) {
        self.reportsKey = reportsKey
        self.record = record
        self.category = category
        _original = State(initialValue: values)
        _draft = State(initialValue: values)
    }

    var body: some View {
        let reports = store.plan[keyPath: reportsKey]
        let items = reports.items.filter { $0.category == category }
        NavigationStack {
            Form {
                Section {
                    ForEach(items) { item in
                        let reference = reports.reference(for: item)
                        let outside = reference?.isOutside(draft[item.id], unit: item.unit) == true
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text([item.name, item.unit].filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.subheadline.weight(.medium))
                                Spacer()
                                Button {
                                    referenceItem = item
                                } label: {
                                    Image(systemName: "slider.horizontal.3")
                                        .frame(minWidth: 44, minHeight: 44)
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("編輯\(item.name)設定")
                            }
                            HealthReportReferenceLabel(item: item, reference: reference)
                            TextField("數值或檢查結果", text: Binding(
                                get: { draft[item.id] ?? "" },
                                set: { draft[item.id] = $0 }
                            ), axis: .vertical)
                            .foregroundStyle(outside ? Color.red : Color.primary)
                            .accessibilityLabel(item.name)
                            if outside {
                                Label("超出參考範圍", systemImage: "exclamationmark.circle")
                                    .font(.caption)
                                    .foregroundStyle(.red)
                            }
                        }
                    }
                } header: {
                    Text(category)
                } footer: {
                    Text("可輸入數字、帶有大於或小於符號的結果，或報告上的文字。清空欄位即可移除這筆紀錄的值。")
                }
            }
            .vitaPage()
            .navigationTitle(Catalog.displayKey(record))
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $referenceItem) { item in
                EditHealthReportItem(reportsKey: reportsKey, category: category, item: item,
                                     customReference: reports.referenceOverrides?[item.id],
                                     referenceOnly: true)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        let changed = items.filter { original[$0.id] != draft[$0.id] }
                        if changed.isEmpty || store.update(reloadWidgets: false, { plan in
                            for item in changed {
                                plan[keyPath: reportsKey].setResult(draft[item.id] ?? "", itemID: item.id, on: record)
                            }
                        }) { dismiss() }
                    }
                }
            }
        }
    }
}

struct EditHealthReportItem<Catalog: MeasurementReportCatalog>: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    private let reportsKey: WritableKeyPath<Plan, MeasurementReports<Catalog>>
    private let item: HealthReportItem?
    private let referenceOnly: Bool
    @State private var name: String
    @State private var unit: String
    @State private var category: String
    @State private var newCategory = ""
    @State private var lower = ""
    @State private var upper = ""
    @State private var referenceText = ""

    init(reportsKey: WritableKeyPath<Plan, MeasurementReports<Catalog>>, category: String,
         item: HealthReportItem? = nil, customReference: HealthReportReference? = nil,
         referenceOnly: Bool = false) {
        self.reportsKey = reportsKey
        self.item = item
        self.referenceOnly = referenceOnly
        _name = State(initialValue: item?.name ?? "")
        _unit = State(initialValue: item?.unit ?? "")
        _category = State(initialValue: item?.category ?? category)
        if let customReference {
            switch customReference {
            case let .range(min, max):
                _lower = State(initialValue: min)
                _upper = State(initialValue: max)
            case let .atLeast(min): _lower = State(initialValue: min)
            case let .atMost(max): _upper = State(initialValue: max)
            case let .text(text): _referenceText = State(initialValue: text)
            default: break
            }
        }
    }

    var body: some View {
        let reports = store.plan[keyPath: reportsKey]
        let title = trimmed(name)
        let group = category.isEmpty ? trimmed(newCategory) : category
        let standard = item.map { current in Catalog.items.contains { $0.id == current.id } } ?? false
        let duplicate = !standard && reports.contains(name: title, in: group, excluding: item?.id)
        let minText = trimmed(lower)
        let maxText = trimmed(upper)
        let note = trimmed(referenceText)
        let minValue = HealthReports.decimalValue(minText)
        let maxValue = HealthReports.decimalValue(maxText)
        let validNumbers = (minText.isEmpty || minValue != nil) && (maxText.isEmpty || maxValue != nil)
        let validOrder = minValue.flatMap { min in maxValue.map { min <= $0 } } ?? true
        let validReference = validNumbers && validOrder && (note.isEmpty || (minText.isEmpty && maxText.isEmpty))
        NavigationStack {
            Form {
                if !standard && !referenceOnly {
                    Section {
                        TextField("項目名稱", text: $name)
                        unitField
                        Picker("分類", selection: $category) {
                            ForEach(reports.categories, id: \.self) { Text($0).tag($0) }
                            Text("新增分類…").tag("")
                        }
                        if category.isEmpty { TextField("新分類名稱", text: $newCategory) }
                        if duplicate { Text("此分類已有同名項目。").foregroundStyle(.secondary) }
                    }
                } else if let item {
                    Section {
                        LabeledContent("檢查項目", value: item.name)
                        if !standard { unitField }
                    }
                }
                Section {
                    if let item, let reference = item.reference {
                        LabeledContent("報告原始參考值", value: reference.label(unit: item.unit))
                    }
                    TextField("下限（選填）", text: $lower).keyboardType(.numbersAndPunctuation)
                    TextField("上限（選填）", text: $upper).keyboardType(.numbersAndPunctuation)
                    TextField("或輸入文字參考值", text: $referenceText)
                    if !validReference {
                        Text("請填有效的數值範圍，或只填文字。").foregroundStyle(.red)
                    }
                } header: {
                    Text("自訂參考值")
                } footer: {
                    if item?.reference != nil {
                        Text("數值可只填一側，超出範圍會標紅。全部留白可恢復報告原始參考值。")
                    } else {
                        Text("數值可只填一側，超出範圍會標紅。文字會顯示在結果旁。")
                    }
                }
            }
            .vitaPage()
            .navigationTitle(standard ? "設定參考值" : referenceOnly ? "設定單位與參考值" : item == nil ? "新增檢查項目" : "編輯檢查項目")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        let updated = HealthReportItem(id: item?.id ?? UUID().uuidString, category: group,
                                                       name: title, unit: trimmed(unit))
                        let reference: HealthReportReference?
                        switch (minValue, maxValue) {
                        case (.some(_), .some(_)): reference = .range(minText, maxText)
                        case (.some(_), nil): reference = .atLeast(minText)
                        case (nil, .some(_)): reference = .atMost(maxText)
                        case (nil, nil): reference = note.isEmpty ? nil : .text(note)
                        }
                        if store.update(reloadWidgets: false, { plan in
                            plan[keyPath: reportsKey].saveItem(updated, reference: reference)
                        }) { dismiss() }
                    }
                    .disabled(title.isEmpty || group.isEmpty || duplicate || !validReference)
                }
            }
        }
    }

    private var unitField: some View {
        LabeledContent("單位") {
            TextField("選填", text: $unit)
                .multilineTextAlignment(.trailing)
                .accessibilityLabel("單位")
        }
    }

    private func trimmed(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct ManageHealthReportCategories<Catalog: MeasurementReportCatalog>: View {
    @EnvironmentObject private var store: Store
    let reportsKey: WritableKeyPath<Plan, MeasurementReports<Catalog>>
    @State private var sorting: EditMode = .inactive
    @State private var editing: Category?
    @State private var deleting: Category?
    @State private var name = ""

    init(reportsKey: WritableKeyPath<Plan, MeasurementReports<Catalog>>) {
        self.reportsKey = reportsKey
    }

    private struct Category: Identifiable {
        let name: String
        var id: String { name }
    }

    var body: some View {
        let categories = store.plan[keyPath: reportsKey].categories
        List {
            Section {
                ForEach(categories, id: \.self) { category in
                    Text(category)
                        .swipeActions(allowsFullSwipe: false) {
                            if !MeasurementReports<Catalog>.standardCategories.contains(category) {
                                Button("刪除", role: .destructive) { deleting = Category(name: category) }
                                Button("重新命名") {
                                    name = category
                                    editing = Category(name: category)
                                }
                                .tint(.ritualGreen)
                            }
                        }
                }
                .onMove { offsets, destination in
                    var order = categories
                    order.move(fromOffsets: offsets, toOffset: destination)
                    store.update(reloadWidgets: false) { $0[keyPath: reportsKey].setCategoryOrder(order) }
                }
            } footer: {
                Text("點「排序」後拖動分類。向左滑動自訂分類，可重新命名或刪除。")
            }
        }
        .environment(\.editMode, $sorting)
        .vitaPage()
        .navigationTitle("管理檢查分類")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(sorting.isEditing ? "完成" : "排序") {
                    withAnimation { sorting = sorting.isEditing ? .inactive : .active }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    name = ""
                    editing = Category(name: "")
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("新增分類")
            }
        }
        .alert(editing?.name.isEmpty == false ? "重新命名分類" : "新增分類",
               isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } }),
               presenting: editing) { category in
            TextField("分類名稱", text: $name)
            Button("取消", role: .cancel) {}
            Button("儲存") {
                let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
                store.update(reloadWidgets: false) {
                    $0[keyPath: reportsKey].saveCategory(title, replacing: category.name.isEmpty ? nil : category.name)
                }
            }
            .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                      categories.contains(name.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
        .sheet(item: $deleting) { category in
            DeleteHealthReportCategory(reportsKey: reportsKey, category: category.name)
        }
    }
}

private struct DeleteHealthReportCategory<Catalog: MeasurementReportCatalog>: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var destination: String?
    let reportsKey: WritableKeyPath<Plan, MeasurementReports<Catalog>>
    let category: String

    var body: some View {
        let reports = store.plan[keyPath: reportsKey]
        let items = reports.customItems.filter { $0.category == category }
        let destinations = reports.categories.filter { candidate in
            candidate != category && items.allSatisfy { !reports.contains(name: $0.name, in: candidate) }
        }
        NavigationStack {
            Form {
                LabeledContent("分類", value: category)
                if !items.isEmpty {
                    Section {
                        Picker("移至分類", selection: $destination) {
                            Text("選擇分類").tag(nil as String?)
                            ForEach(destinations, id: \.self) { Text($0).tag(Optional($0)) }
                        }
                    } footer: {
                        Text("刪除分類前，先選擇要將 \(items.count) 個項目移到哪裡。參考值與歷次結果會一起保留。")
                    }
                }
            }
            .vitaPage()
            .navigationTitle("刪除檢查分類")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("刪除", role: .destructive) {
                        if store.update(reloadWidgets: false, {
                            $0[keyPath: reportsKey].removeCategory(category, movingTo: destination)
                        }) { dismiss() }
                    }
                    .disabled(!items.isEmpty && destination.map { destinations.contains($0) } != true)
                }
            }
        }
    }
}
