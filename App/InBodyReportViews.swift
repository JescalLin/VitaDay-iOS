import SwiftUI

struct InBodyReportsView: View {
    @EnvironmentObject private var store: Store
    @State private var selectedDay: String?
    @State private var comparisonDay: String?
    @State private var addingItem = false

    var body: some View {
        let reports = store.plan.inBodyReports
        let savedDays = reports.results.keys.sorted(by: >)
        let today = Date()
        let day = selectedDay ?? savedDays.first ?? Plan.key(today)
        let others = savedDays.filter { $0 != day }
        let baseline = comparisonDay.flatMap { others.contains($0) ? $0 : nil } ?? others.first { $0 < day }

        List {
            Section {
                DatePicker("量測日期", selection: Binding(
                    get: { Plan.date(forKey: day) ?? today },
                    set: { select(Plan.key($0)) }
                ), displayedComponents: .date)
                .environment(\.calendar, Calendar(identifier: .gregorian))
                .environment(\.locale, Locale(identifier: "zh_TW"))

                if !savedDays.isEmpty {
                    Menu("選擇已記錄日期") {
                        ForEach(savedDays, id: \.self) { saved in
                            Button(Plan.displayDate(saved)) { select(saved) }
                        }
                    }
                }
                if !others.isEmpty {
                    Picker("比較日期", selection: Binding(get: { baseline }, set: { comparisonDay = $0 })) {
                        if baseline == nil { Text("選擇日期").tag(nil as String?) }
                        ForEach(others, id: \.self) { Text(Plan.displayDate($0)).tag(Optional($0)) }
                    }
                }
            } footer: {
                Text("選擇量測日期後，點進分類填寫報告上的數值。同一天的數值會存成一筆紀錄。")
            }

            Section("量測分類") {
                NavigationLink {
                    ManageHealthReportCategories(reportsKey: \Plan.inBodyReports)
                } label: {
                    Label("管理分類與排序", systemImage: "line.3.horizontal")
                }
                ForEach(reports.categories, id: \.self) { category in
                    let items = reports.items.filter { $0.category == category }
                    let count = items.filter { reports.results[day]?[$0.id] != nil }.count
                    NavigationLink {
                        MeasurementReportCategoryView(reportsKey: \Plan.inBodyReports, category: category,
                                                      record: day, baseline: baseline)
                    } label: {
                        LabeledContent(category, value: "\(count)/\(items.count)")
                    }
                }
                Button { addingItem = true } label: {
                    Label("新增自訂項目", systemImage: "plus")
                }
            }
        }
        .vitaPage()
        .navigationTitle("InBody")
        .sheet(isPresented: $addingItem) {
            EditHealthReportItem(reportsKey: \Plan.inBodyReports, category: InBodyReports.standardCategories[0])
        }
    }

    private func select(_ day: String) {
        selectedDay = day
        comparisonDay = nil
    }
}
