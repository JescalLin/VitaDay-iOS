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
            }
            Section("檢查分類") {
                ForEach(reports.categories, id: \.self) { category in
                    let items = reports.items.filter { $0.category == category }
                    let count = items.filter { reports.results[year]?[$0.id] != nil }.count
                    NavigationLink {
                        HealthReportCategoryView(category: category, year: year, baseline: baseline)
                    } label: {
                        LabeledContent(category, value: "\(count)/\(items.count)")
                    }
                }
                Button { addingItem = true } label: { Label("新增自訂項目", systemImage: "plus") }
            }
        }
        .navigationTitle("健康報告")
        .toolbar {
            Button { addingItem = true } label: { Image(systemName: "plus") }
                .accessibilityLabel("新增自訂檢查項目")
        }
        .sheet(isPresented: $addingItem) { AddHealthReportItem() }
    }
}

private struct HealthReportCategoryView: View {
    @EnvironmentObject private var store: Store
    let category: String
    let year: Int
    let baseline: Int?
    @State private var editing = false

    var body: some View {
        let reports = store.plan.healthReports
        let items = reports.items.filter { $0.category == category }
        let values = reports.results[year] ?? [:]
        List {
            Section {
                Button { editing = true } label: {
                    Label("填寫 \(String(year)) 年結果", systemImage: "square.and.pencil")
                }
            }
            ForEach(items) { item in
                let current = values[item.id]
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.name).font(.headline)
                    if !item.unit.isEmpty { Text(item.unit).font(.caption).foregroundStyle(.secondary) }
                    HealthReportReferenceLabel(item: item)
                    resultRow(year, value: current, item: item)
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
            }
        }
        .navigationTitle(category)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $editing) {
            EditHealthReportResults(year: year, category: category, items: items, values: values)
        }
    }

    private func resultRow(_ year: Int, value: String?, item: HealthReportItem) -> some View {
        let outside = item.reference?.isOutside(value, unit: item.unit) == true
        return LabeledContent(String(year)) {
            Text(value ?? "未填寫")
                .foregroundStyle(outside ? Color.red : Color.secondary)
                .accessibilityLabel(outside ? "\(value ?? "")，超出參考範圍" : (value ?? "未填寫"))
        }
    }
}

private struct HealthReportReferenceLabel: View {
    let item: HealthReportItem

    var body: some View {
        if let reference = item.reference {
            Text("參考值 \(reference.label(unit: item.unit))")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

private struct EditHealthReportResults: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let year: Int
    let category: String
    let items: [HealthReportItem]
    @State private var original: [String: String]
    @State private var draft: [String: String]

    init(year: Int, category: String, items: [HealthReportItem], values: [String: String]) {
        self.year = year
        self.category = category
        self.items = items
        _original = State(initialValue: values)
        _draft = State(initialValue: values)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(items) { item in
                        let outside = item.reference?.isOutside(draft[item.id], unit: item.unit) == true
                        VStack(alignment: .leading, spacing: 5) {
                            Text([item.name, item.unit].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.subheadline.weight(.medium))
                            HealthReportReferenceLabel(item: item)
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
                    Text("可輸入數字、帶有大於或小於符號的結果，或報告上的文字。清空欄位即可移除該年度的值。")
                }
            }
            .navigationTitle("\(String(year)) 年健檢")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        let changed = items.filter { original[$0.id] != draft[$0.id] }
                        if changed.isEmpty || store.update(reloadWidgets: false, { plan in
                            for item in changed {
                                plan.healthReports.setResult(draft[item.id] ?? "", itemID: item.id, year: year)
                            }
                        }) { dismiss() }
                    }
                }
            }
        }
    }
}

private struct AddHealthReportItem: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var unit = ""
    @State private var category = HealthReportItem.standard[0].category
    @State private var newCategory = ""

    var body: some View {
        let reports = store.plan.healthReports
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let group = category.isEmpty ? newCategory.trimmingCharacters(in: .whitespacesAndNewlines) : category
        let duplicate = reports.contains(name: title, in: group)
        NavigationStack {
            Form {
                TextField("項目名稱", text: $name)
                TextField("單位（選填）", text: $unit)
                Picker("分類", selection: $category) {
                    ForEach(reports.categories, id: \.self) { Text($0).tag($0) }
                    Text("新增分類…").tag("")
                }
                if category.isEmpty { TextField("新分類名稱", text: $newCategory) }
                if duplicate { Text("此分類已有同名項目。").foregroundStyle(.secondary) }
            }
            .navigationTitle("新增檢查項目")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("新增") {
                        let item = HealthReportItem(id: UUID().uuidString, category: group, name: title,
                                                    unit: unit.trimmingCharacters(in: .whitespacesAndNewlines))
                        if store.update(reloadWidgets: false, { plan in
                            if !plan.healthReports.contains(name: title, in: group) {
                                plan.healthReports.customItems.append(item)
                            }
                        }) { dismiss() }
                    }
                    .disabled(title.isEmpty || group.isEmpty || duplicate)
                }
            }
        }
    }
}
