import SwiftUI

struct ChallengeCard: View {
    @EnvironmentObject private var store: Store
    let date: Date

    var body: some View {
        let round = store.plan.challenges.last
        let day = round?.day(on: date) ?? 0
        RitualCard {
            VStack(alignment: .leading, spacing: 10) {
                NavigationLink {
                    ChallengeView()
                } label: {
                    HStack {
                        VitaGlyph(symbol: "checkmark.seal.fill", tint: .ritualGreen)
                        Text("Operation 66").font(.headline).foregroundStyle(Color.primary)
                        Spacer()
                        Text(round == nil ? "開始挑戰" : "查看進度").font(.subheadline)
                        Image(systemName: "chevron.right").font(.caption)
                    }
                }
                if let round {
                    if (1...Operation66.duration).contains(day) {
                        ChallengeChecklist(round: round, day: day)
                    } else {
                        Text(day < 1 ? "這天尚未開始挑戰" : "挑戰已結束，達標 \(round.stats(through: day).total) 天")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("選好每天要做的事，連續記錄 66 天。")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct ChallengeChecklist: View {
    @EnvironmentObject private var store: Store
    let round: Operation66
    let day: Int

    var body: some View {
        let done = round.checks[day] ?? []
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("第 \(day) / 66 天")
                Spacer()
                Text(round.complete(day) ? "全部完成" : "已完成 \(done.count) / \(round.tasks.count)")
            }
            .font(.subheadline.bold()).monospacedDigit()
            ProgressView(value: Double(done.count), total: Double(round.tasks.count))
                .tint(Color.ritualGreen).padding(.vertical, 8)
            ForEach(round.tasks.indices, id: \.self) { index in
                let checked = done.contains(index)
                Button {
                    store.update { plan in
                        guard let last = plan.challenges.indices.last,
                              plan.challenges[last].id == round.id else { return }
                        plan.challenges[last].toggle(index, day: day)
                    }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                            .font(.title2).foregroundStyle(checked ? Color.ritualGreen : Color.secondary)
                        Text(round.tasks[index]).strikethrough(checked)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(checked ? "已完成" : "未完成")
            }
        }
    }
}

struct ChallengeView: View {
    @EnvironmentObject private var store: Store
    @State private var selected: Int?
    @State private var editing = false

    var body: some View {
        TimelineView(.everyMinute) { context in
            List {
                if let round = store.plan.challenges.last {
                    let today = round.day(on: context.date)
                    let day = min(selected ?? today, today, Operation66.duration)
                    let stats = round.stats(through: today)
                    Section {
                        VitaSummary(title: "\(Plan.displayDate(round.start)) 起",
                                    figure: stats.total == 66 ? "完成 66 天！" : "達標 \(stats.total) / 66 天",
                                    footnote: "目前連續 \(stats.streak) 天   ·   最長 \(stats.best) 天",
                                    symbol: "flag.checkered", fraction: Double(stats.total) / 66)
                    }
                    if day > 0, let date = round.date(for: day) {
                        Section {
                            ChallengeChecklist(round: round, day: day)
                        } header: {
                            HStack {
                                Text(Plan.displayDate(date))
                                Spacer()
                                if day != today && (1...66).contains(today) {
                                    Button("回到今天") { selected = nil }
                                }
                            }
                        }
                    }
                    Section {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 6), spacing: 6) {
                            ForEach(1...Operation66.duration, id: \.self) { number in
                                dayButton(round, number: number, selected: day, today: today)
                            }
                        }
                    } header: {
                        Text("66 天紀錄")
                    } footer: {
                        Text("深綠代表達標，淺綠代表部分完成。點選已到的日期可補打或取消。漏一天會中斷連續紀錄，挑戰照常進行。")
                    }
                } else {
                    Section("挑戰方式") {
                        Text("從今天開始，每天完成所有任務就算達標。66 天內可以補打，漏打不用重來。")
                    }
                }
                Section {
                    Button(store.plan.challenges.isEmpty ? "設定每日任務" : "開始新一輪") { editing = true }
                }
                if store.plan.challenges.count > 1 {
                    Section("歷次挑戰") {
                        ForEach(Array(store.plan.challenges.dropLast().reversed())) { past in
                            DisclosureGroup("\(Plan.displayDate(past.start)) 起 · 達標 \(past.stats(through: 66).total) 天") {
                                ForEach(past.tasks.indices, id: \.self) { index in
                                    let count = past.checks.values.filter { $0.contains(index) }.count
                                    LabeledContent(past.tasks[index], value: "\(count) 天")
                                }
                            }
                        }
                    }
                }
            }
        }
        .vitaPage()
        .navigationTitle("Operation 66")
        .sheet(isPresented: $editing) {
            ChallengeSetup(previous: store.plan.challenges.last) { selected = nil }
        }
    }

    private func dayButton(_ round: Operation66, number: Int, selected: Int, today: Int) -> some View {
        let done = round.complete(number)
        let partial = round.checks[number] != nil
        let fill = done ? Color.vitaPine : (partial ? Color.ritualMint : Color.secondary.opacity(0.1))
        return Button {
            self.selected = number
        } label: {
            Text("\(number)").font(.subheadline.bold().monospacedDigit())
                .foregroundStyle(done ? Color.white : (partial ? Color.black : Color.primary))
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(fill, in: RoundedRectangle(cornerRadius: 10))
                .overlay {
                    if number == selected {
                        RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary, lineWidth: 2)
                    }
                }
        }
        .buttonStyle(.plain).disabled(number > today)
        .opacity(number > today ? 0.35 : 1)
        .accessibilityLabel("第 \(number) 天")
        .accessibilityValue(done ? "已達標" : (partial ? "部分完成" : "未打卡"))
    }
}

private struct ChallengeSetup: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let previous: Operation66?
    let started: () -> Void
    private struct Draft: Identifiable {
        let id = UUID()
        var title: String
    }
    @State private var drafts: [Draft]
    private var tasks: [String] { drafts.map(\.title) }
    @State private var confirming = false

    init(previous: Operation66?, started: @escaping () -> Void) {
        self.previous = previous
        self.started = started
        _drafts = State(initialValue: (previous?.tasks ?? Operation66.defaults).map { Draft(title: $0) })
    }

    var body: some View {
        let valid = Operation66(start: Date(), tasks: tasks).isValid
        NavigationStack {
            Form {
                Section {
                    ForEach($drafts) { $draft in
                        TextField("每日任務", text: $draft.title)
                    }.onDelete { drafts.remove(atOffsets: $0) }
                    if tasks.count < 12 {
                        Button("新增任務", systemImage: "plus") { drafts.append(Draft(title: "")) }
                    }
                } header: {
                    Text("每日任務")
                } footer: {
                    Text(valid ? "左滑可刪除。開始後本輪任務固定，每天全部完成才算達標。" : "請設定 1 至 12 項任務，每項最多 60 字，不能留白或重複。")
                }
                Button("套用建議任務") { drafts = Operation66.defaults.map { Draft(title: $0) } }
                Button("從今天開始 66 天") {
                    if previous == nil { start() } else { confirming = true }
                }.disabled(!valid)
            }
            .navigationTitle("設定自律挑戰")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
            .alert("要開始新一輪嗎？", isPresented: $confirming) {
                Button("取消", role: .cancel) {}
                Button("開始新一輪") { start() }
            } message: {
                Text("本輪將封存，保留紀錄但無法再補打。")
            }
        }
    }

    private func start() {
        let round = Operation66(start: Date(), tasks: tasks)
        guard round.isValid, store.update(reloadWidgets: true, { $0.challenges.append(round) }) else { return }
        started()
        dismiss()
    }
}
