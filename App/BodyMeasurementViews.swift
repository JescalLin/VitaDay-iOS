import SwiftUI

struct BodyMeasurementsView: View {
    @EnvironmentObject private var store: Store
    @State private var editing: BodyMeasurement?

    var body: some View {
        let records = store.plan.bodyMeasurements.sorted { $0.date > $1.date }
        List {
            Section("最新紀錄") {
                LabeledContent("身高", value: formatted(records.compactMap(\.heightCM).first, unit: "cm"))
                LabeledContent("體重", value: formatted(records.compactMap(\.weightKG).first, unit: "kg"))
                Button {
                    editing = BodyMeasurement()
                } label: {
                    Label("新增紀錄", systemImage: "plus")
                }
            }
            Section("歷史紀錄") {
                if records.isEmpty {
                    Text("目前沒有身高或體重紀錄。").foregroundStyle(.secondary)
                }
                ForEach(records) { record in
                    Button {
                        editing = record
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(Plan.displayDate(record.date)) \(record.date.formatted(date: .omitted, time: .shortened))")
                                .monospacedDigit()
                                .foregroundStyle(.primary)
                            HStack {
                                if let height = record.heightCM { Text("身高 \(formatted(height, unit: "cm"))") }
                                if let weight = record.weightKG { Text("體重 \(formatted(weight, unit: "kg"))") }
                            }
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions {
                        Button("刪除", role: .destructive) {
                            store.update { $0.bodyMeasurements.removeAll { $0.id == record.id } }
                        }
                    }
                }
            }
        }
        .navigationTitle("身高與體重")
        .sheet(item: $editing) { record in
            EditBodyMeasurement(record: record)
        }
    }

    private func formatted(_ value: Double?, unit: String) -> String {
        guard let value else { return "—" }
        return "\(value.formatted(.number.precision(.fractionLength(0...2)))) \(unit)"
    }
}

private struct EditBodyMeasurement: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var height: String
    @State private var weight: String
    private let id: UUID

    init(record: BodyMeasurement) {
        id = record.id
        _date = State(initialValue: record.date)
        _height = State(initialValue: record.heightCM.map { $0.formatted(.number.grouping(.never)) } ?? "")
        _weight = State(initialValue: record.weightKG.map { $0.formatted(.number.grouping(.never)) } ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("測量時間", selection: $date, in: ...Date())
                    .environment(\.locale, Locale(identifier: "zh_TW"))
                Section {
                    TextField("身高（cm）", text: $height).keyboardType(.decimalPad)
                    TextField("體重（kg）", text: $weight).keyboardType(.decimalPad)
                } footer: {
                    Text("可只填身高或體重。")
                }
            }
            .navigationTitle("測量紀錄")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        guard let record = draft else { return }
                        if store.update({ plan in
                            if let index = plan.bodyMeasurements.firstIndex(where: { $0.id == id }) {
                                plan.bodyMeasurements[index] = record
                            } else {
                                plan.bodyMeasurements.append(record)
                            }
                        }) { dismiss() }
                    }
                    .disabled(draft == nil)
                }
            }
        }
    }

    private var draft: BodyMeasurement? {
        let heightText = height.trimmingCharacters(in: .whitespacesAndNewlines)
        let weightText = weight.trimmingCharacters(in: .whitespacesAndNewlines)
        let separator = Locale.current.decimalSeparator ?? "."
        let heightCM = Double(heightText.replacingOccurrences(of: separator, with: "."))
        let weightKG = Double(weightText.replacingOccurrences(of: separator, with: "."))
        guard heightText.isEmpty || heightCM != nil, weightText.isEmpty || weightKG != nil else { return nil }
        let record = BodyMeasurement(id: id, date: date, heightCM: heightCM, weightKG: weightKG)
        return record.isValid ? record : nil
    }
}
