import AppIntents
import Foundation
import WidgetKit

struct LogDrinkIntent: AppIntent {
    static let title: LocalizedStringResource = "飲水打卡"
    static let isDiscoverable = false

    @Parameter(title: "飲品") var presetID: String
    @Parameter(title: "容量") var milliliters: Int

    init() {}

    init(preset: DrinkPreset) {
        presetID = preset.id.uuidString
        milliliters = preset.milliliters
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: presetID) else { return .result() }
        try PlanRepository.widget().update { plan in
            guard plan.hydration.presets.contains(where: { $0.id == id && $0.milliliters == milliliters }),
                  plan.hydration.log(presetID: id) else {
                throw PlanRepositoryError.changedDrink
            }
        }
        WidgetCenter.shared.reloadTimelines(ofKind: PlanRepository.widgetKind)
        WidgetCenter.shared.reloadTimelines(ofKind: PlanRepository.hydrationWidgetKind)
        return .result()
    }
}

struct TakeSupplementIntent: AppIntent {
    static let title: LocalizedStringResource = "用藥打卡"
    static let isDiscoverable = false

    @Parameter(title: "品項") var itemID: String
    @Parameter(title: "日期") var dateKey: String

    init() {}

    init(itemID: UUID, date: Date) {
        self.itemID = itemID.uuidString
        dateKey = Plan.key(date)
    }

    func perform() async throws -> some IntentResult {
        let now = Date()
        guard Plan.key(now) == dateKey, let id = UUID(uuidString: itemID) else { return .result() }
        try PlanRepository.widget().update { $0.markPendingAsTaken(now, id: id) }
        return .result()
    }
}

struct FinishHabitIntent: AppIntent {
    static let title: LocalizedStringResource = "完成自律任務"
    static let isDiscoverable = false
    @Parameter(title: "挑戰") var roundID: String
    @Parameter(title: "任務") var index: Int
    @Parameter(title: "日期") var dateKey: String

    init() {}
    @Parameter(title: "任務內容") var expectedTitle: String?
    init(round: UUID, task: Int, date: Date, title: String) {
        expectedTitle = title
        roundID = round.uuidString
        index = task
        dateKey = Plan.key(date)
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: roundID) else { return .result() }
        let now = Date()
        try PlanRepository.widget().update {
            if let expectedTitle {
                guard let round = $0.challenges.last, round.id == id, round.tasks.indices.contains(index),
                      round.mission(round.day(on: now), index).title == expectedTitle else { return }
            }
            $0.finishTask(round: id, index: index, key: dateKey, now: now)
        }
        WidgetCenter.shared.reloadTimelines(ofKind: PlanRepository.challengeKind)
        return .result()
    }
}

struct FinishTrainingIntent: AppIntent {
    static let title: LocalizedStringResource = "完成今日運動"
    static let isDiscoverable = false
    @Parameter(title: "課表") var workout: String
    @Parameter(title: "日期") var dateKey: String

    init() {}
    init(workout: String, date: Date) {
        self.workout = workout
        dateKey = Plan.key(date)
    }

    func perform() async throws -> some IntentResult {
        try PlanRepository.widget().update {
            $0.finishTraining(key: dateKey, title: workout, now: Date())
        }
        WidgetCenter.shared.reloadTimelines(ofKind: PlanRepository.trainingKind)
        return .result()
    }
}
