import SwiftUI
import WidgetKit

@MainActor final class Store: ObservableObject {
    @Published private(set) var plan = Plan()
    @Published private(set) var ready = false
    @Published private(set) var corosConnected = COROSClient.connected
    // Only signal completed activity imports, never a dashboard redraw or a sleep update.
    private(set) var activityImportID = ""
    @Published private(set) var corosSyncing = false
    @Published private(set) var corosHistoryProgress: String?
    @Published private(set) var corosStatus: String?
    @Published var error: String?
    let reminders = ReminderCenter()
#if VITADAY_HEALTHKIT
    let healthWater = HealthWaterSync()
#endif
    private var repository: PlanRepository?
    private var syncTask: Task<Void, Never>?

    func activate() {
        if load() { syncCOROS(automatic: true) }
    }

    @discardableResult func load() -> Bool {
        do {
            let repository = try localRepository()
            plan = try repository.openForApp()
            if !ready {
                self.repository = repository
                ready = true
                error = nil
                WidgetCenter.shared.reloadAllTimelines()
            }
            reminders.sync(plan.reminderRequests)
#if VITADAY_HEALTHKIT
            healthWater.sync(plan.hydration)
#endif
            return true
        } catch {
            self.error = "無法讀取本機資料，未覆寫原始檔案：\(error.localizedDescription)"
            return false
        }
    }

    func syncCOROS(restartHistory: Bool = false, automatic: Bool = false) {
        if automatic && UserDefaults.standard.string(forKey:"watch.brand") == "Garmin" { return }
        guard ready, !corosSyncing else { return }
        corosConnected = COROSClient.connected
        guard corosConnected else { return }
        if restartHistory {
            guard update(reloadWidgets: false, {
                $0.corosTraining.activityHistoryStart = nil
                $0.corosTraining.activitySyncThrough = nil
                $0.corosTraining.sleepHistoryStart = nil
                $0.corosTraining.sleepSyncThrough = nil
            }) else { return }
        }
        corosSyncing = true
        corosStatus = nil
        syncTask = Task {
            defer {
                syncTask = nil
                WidgetCenter.shared.reloadTimelines(ofKind: PlanRepository.trainingKind)
                WidgetCenter.shared.reloadTimelines(ofKind: PlanRepository.mileageKind)
                corosHistoryProgress = nil
                corosSyncing = false
            }
            do {
                let connection = try await COROSClient.openConnection()
                let data = try await COROSClient.importLatest(
                    using: connection,
                    activitySyncThrough: plan.corosTraining.activitySyncThrough,
                    sleepSyncThrough: plan.corosTraining.sleepSyncThrough
                )
                try Task.checkCancellation()
                var missing = data.missingSections
                if data.schedule != nil || data.activities != nil || data.sleep != nil {
                    guard update(reloadWidgets: false, {
                        $0.corosTraining.merge(schedule: data.schedule, covering: data.dates,
                                               activities: data.activities, sleep: data.sleep)
                        if data.activities != nil {
                            let start = data.activityDates.lowerBound
                            $0.corosTraining.activityHistoryStart = min($0.corosTraining.activityHistoryStart ?? start, start)
                            $0.corosTraining.activitySyncThrough = data.activityDates.upperBound
                        }
                        if data.sleep != nil {
                            let start = data.sleepDates.lowerBound
                            $0.corosTraining.sleepHistoryStart = min($0.corosTraining.sleepHistoryStart ?? start, start)
                            $0.corosTraining.sleepSyncThrough = data.sleepDates.upperBound
                        }
                    }) else { return }
                }
                if data.activities != nil { activityImportID = UUID().uuidString }
                let health = plan.corosHealth
                let recent = health.updated.values.max().map { Calendar.current.isDateInToday($0) && abs($0.timeIntervalSinceNow) < 900 } ?? false
                if !automatic || !recent || health.updated.count < COROSHealth.Source.allCases.count {
                    corosHistoryProgress = "正在同步 HRV、健康與 EvoLab"
                    let (batch, failed) = try await COROSClient.health(using: connection, initial: restartHistory || health.updated.isEmpty)
                    try Task.checkCancellation()
                    if !batch.updated.isEmpty || !batch.days.isEmpty {
                        guard update(reloadWidgets: false, { $0.corosHealth.merge(batch) }) else { return }
                        WidgetCenter.shared.reloadTimelines(ofKind: PlanRepository.healthKind)
                    }
                    missing += failed
                    corosHistoryProgress = nil
                }
                if !missing.isEmpty {
                    corosStatus = "\(missing.joined(separator: "、"))未更新，下次開啟 VitaDay 時會重試。"
                }
                try await backfillCOROSHistory(using: connection)
            } catch is CancellationError {
                return
            } catch COROSClient.Failure.authorizationExpired {
                try? COROSClient.disconnect()
                corosConnected = false
                corosStatus = COROSClient.Failure.authorizationExpired.localizedDescription
            } catch {
                if Task.isCancelled { return }
                corosStatus = error.localizedDescription
            }
        }
    }

    private func backfillCOROSHistory(using connection: COROSClient.Connection) async throws {
        var messages = [corosStatus].compactMap { $0 }
        do {
            try await backfillCOROSSleep(using: connection)
        } catch is CancellationError {
            throw CancellationError()
        } catch COROSClient.Failure.authorizationExpired {
            throw COROSClient.Failure.authorizationExpired
        } catch {
            let remaining = plan.corosTraining.sleepHistoryStart.flatMap(COROSTraining.previousSleepRange(before:))
            messages.append(historyFailure("睡眠", remaining: remaining, error: error))
        }
        do {
            try await backfillCOROSActivities(using: connection)
        } catch is CancellationError {
            throw CancellationError()
        } catch COROSClient.Failure.authorizationExpired {
            throw COROSClient.Failure.authorizationExpired
        } catch {
            let remaining = plan.corosTraining.activityHistoryStart.flatMap(COROSTraining.previousActivityRange(before:))
            messages.append(historyFailure("活動", remaining: remaining, error: error))
        }
        corosStatus = messages.isEmpty ? nil : messages.joined(separator: "\n")
    }

    private func historyFailure(_ section: String, remaining: ClosedRange<String>?, error: Error) -> String {
        let message = "歷史\(section)同步中斷。"
        guard let remaining else { return message + error.localizedDescription }
        let resumeDate = Plan.displayDate(remaining.upperBound)
        return message + "下次會從 \(resumeDate) 往前接續。\(error.localizedDescription)"
    }

    private func backfillCOROSSleep(using connection: COROSClient.Connection) async throws {
        while let cursor = plan.corosTraining.sleepHistoryStart,
              let range = COROSTraining.previousSleepRange(before: cursor) {
            corosHistoryProgress = "正在補齊 \(Plan.displayDate(range.upperBound)) 以前的睡眠"
            try Task.checkCancellation()
            let batch = try await COROSClient.importSleepBatch(in: range, using: connection)
            try Task.checkCancellation()
            guard update(reloadWidgets: false, {
                guard $0.corosTraining.sleepHistoryStart == cursor else { return }
                $0.corosTraining.merge(schedule: nil, covering: batch.dates, activities: nil, sleep: batch.records)
                $0.corosTraining.sleepHistoryStart = batch.dates.lowerBound
            }) else { return }
        }
    }

    private func backfillCOROSActivities(using connection: COROSClient.Connection) async throws {
        while let cursor = plan.corosTraining.activityHistoryStart,
              let range = COROSTraining.previousActivityRange(before: cursor) {
            corosHistoryProgress = "正在補齊歷史活動"
            try Task.checkCancellation()
            let batch = try await COROSClient.importActivityBatch(in: range, using: connection)
            try Task.checkCancellation()
            guard update(reloadWidgets: false, {
                guard $0.corosTraining.activityHistoryStart == cursor else { return }
                $0.corosTraining.merge(schedule: nil, covering: batch.dates, activities: batch.records)
                $0.corosTraining.activityHistoryStart = batch.dates.lowerBound
            }) else { return }
        }
    }

    // Join an existing sync if one is already running. The regular importer
    // commits each complete date window before moving the history cursor.
    func syncActivityHistory() async {
        if !corosSyncing { syncCOROS() }
        await syncTask?.value
    }

    func disconnectCOROS() {
        guard !corosSyncing else { return }
        do {
            try COROSClient.disconnect()
            corosConnected = false
            corosStatus = "已中斷連結。已匯入的紀錄保存在 VitaDay。"
        } catch {
            corosStatus = error.localizedDescription
        }
    }

    @discardableResult func update(reloadWidgets: Bool = true, _ action: (inout Plan) throws -> Void) -> Bool {
        save(reloadWidgets: reloadWidgets) { try $0.update(action) }
    }

    @discardableResult func replacePlan(with replacement: Plan) -> Bool {
        if ready {
            let saved = save { try $0.replace(with: replacement) }
            if saved {
                syncTask?.cancel()
                WidgetCenter.shared.reloadAllTimelines()
            }
            return saved
        }
        do {
            _ = try localRepository().replace(with: replacement)
            activate()
            return ready
        } catch {
            self.error = "還原失敗：\(error.localizedDescription)"
            return false
        }
    }

    func localRepository() throws -> PlanRepository {
        try repository ?? PlanRepository.app()
    }

    private func save(reloadWidgets: Bool = true, _ action: (PlanRepository) throws -> Plan) -> Bool {
        guard let repository else { return false }
        do {
            let next = try action(repository)
            let requests = next.reminderRequests
            if requests != plan.reminderRequests { reminders.sync(requests) }
            let hydrationChanged = next.hydration.records != plan.hydration.records
#if VITADAY_HEALTHKIT
            if hydrationChanged { healthWater.sync(next.hydration) }
#endif
            let trainingChanged = next.workouts != plan.workouts || next.workoutCheckIns != plan.workoutCheckIns
            let challengeChanged = next.challenges.last != plan.challenges.last
            let racesChanged = next.races != plan.races
            let goalChanged = next.monthlyGoalKM != plan.monthlyGoalKM
            let refreshWidgets = hydrationChanged || next.hydration.presets != plan.hydration.presets ||
                next.hydration.dailyGoal != plan.hydration.dailyGoal
            plan = next
            guard reloadWidgets else { return true }
            if racesChanged { WidgetCenter.shared.reloadTimelines(ofKind: PlanRepository.raceKind) }
            if goalChanged { WidgetCenter.shared.reloadTimelines(ofKind: PlanRepository.mileageKind) }
            if refreshWidgets { WidgetCenter.shared.reloadTimelines(ofKind: PlanRepository.hydrationWidgetKind) }
            WidgetCenter.shared.reloadTimelines(ofKind: PlanRepository.widgetKind)
            if trainingChanged { WidgetCenter.shared.reloadTimelines(ofKind: PlanRepository.trainingKind) }
            if challengeChanged { WidgetCenter.shared.reloadTimelines(ofKind: PlanRepository.challengeKind) }
            return true
        } catch {
            self.error = "儲存失敗：\(error.localizedDescription)"
            return false
        }
    }
    func removeDrink(id: UUID, on date: Date) {
        guard update({ $0.hydration.remove(entryID: id, on: date) }) else { return }
#if VITADAY_HEALTHKIT
        healthWater.stageDeletion(id)
#endif
    }

    func loadTemplate() {
        update { p in
            guard !p.templateImported && p.supplements.isEmpty && p.records.isEmpty else { return }
            let template = Plan.template
            p.workouts = template.workouts
            p.categories = template.categories
            p.supplements = template.supplements
            p.templateImported = true
        }
    }
    func exportJSON() throws -> Data {
        try PlanRepository.encode(plan)
    }
}
