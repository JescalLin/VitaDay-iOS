import Foundation

struct WorkoutCheckIn: Codable, Equatable {
    let title: String
    let completedAt: Date
}

struct BodyMeasurement: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var heightCM: Double? = nil
    var weightKG: Double? = nil

    var isValid: Bool {
        (heightCM != nil || weightKG != nil) &&
        (heightCM.map { $0.isFinite && $0 > 0 } ?? true) &&
        (weightKG.map { $0.isFinite && $0 > 0 } ?? true)
    }
}

struct COROSWorkout: Codable, Identifiable {
    var id: String
    var date: String
    var name: String
    var distanceKM: Double? = nil
    var durationSeconds: Int? = nil
    var trainingLoad: Int? = nil
    var sportType: Int? = nil
    var scheduleSport: WorkoutSport? = nil

    var isRunning: Bool {
        if let sportType { return (100...103).contains(sportType) }
        return name.range(of: #"\b(run|running|treadmill|jog|jogging)\b|\bsport\(10[0-3]\)|跑步|路跑|越野跑"#,
                          options: [.regularExpression, .caseInsensitive]) != nil
    }

    var isValid: Bool {
        !id.isEmpty && Plan.isDateKey(date) && !name.isEmpty &&
        (distanceKM.map { $0.isFinite && $0 >= 0 } ?? true) &&
        (durationSeconds.map { $0 > 0 } ?? true)
    }
}

enum WorkoutSport: String, Codable, Hashable {
    case running, trailRunning, cycling, swimming, strength, walking, hiking, yoga, rest, other

    init?(courseCode: Int) {
        switch courseCode {
        case 1: self = .running
        case 2: self = .cycling
        case 3: self = .swimming
        case 4: self = .strength
        case 5: self = .trailRunning
        default: return nil
        }
    }

    init?(name: String) {
        switch name.lowercased() {
        case _ where name.range(of: #"越野跑|trail[ -]?run"#, options: [.caseInsensitive, .regularExpression]) != nil: self = .trailRunning
        case _ where name.range(of: #"跑|treadmill|\b(run|running|jog|jogging|lsd)\b"#, options: [.caseInsensitive, .regularExpression]) != nil: self = .running
        case let value where value.contains("騎") || value.contains("單車") || value.contains("自行車") || value.contains("cycl") || value.contains("bike"): self = .cycling
        case let value where value.contains("泳") || value.contains("swim"): self = .swimming
        case let value where ["健身", "重訓", "肌力", "力量", "壺鈴", "strength", "weightlifting"].contains(where: { value.contains($0) }): self = .strength
        case let value where value.contains("登山") || value.contains("健行") || value.contains("hiking"): self = .hiking
        case let value where value.contains("步行") || value.contains("走路") || value.contains("散步") || value.contains("walk"): self = .walking
        case let value where value.contains("瑜伽") || value.contains("瑜珈") || value.contains("yoga"): self = .yoga
        case let value where value.hasPrefix("休息") || value == "rest" || value == "rest day": self = .rest
        default: return nil
        }
    }
}

struct COROSSleep: Codable, Identifiable {
    var date: String
    var score: Int? = nil
    var dailyMinutes: Int? = nil
    var mainMinutes: Int? = nil
    var mainPeriodMinutes: Int? = nil
    var napMinutes: Int? = nil
    var awakeMinutes: Int? = nil
    var awakeCount: Int? = nil
    var deepPercent: Int? = nil
    var lightPercent: Int? = nil
    var remPercent: Int? = nil
    var awakePercent: Int? = nil
    var mainWindow: String? = nil
    var napWindows: [String]? = nil

    var id: String { date }
    var totalMinutes: Int? {
        if let dailyMinutes { return dailyMinutes }
        guard mainMinutes != nil || (napMinutes ?? 0) > 0 else { return nil }
        return (mainMinutes ?? 0) + (napMinutes ?? 0)
    }

    var hasData: Bool {
        [score, dailyMinutes, mainMinutes, napMinutes, mainPeriodMinutes].contains { ($0 ?? 0) > 0 } ||
            mainWindow != nil || napWindows?.isEmpty == false
    }

    var isValid: Bool {
        Plan.isDateKey(date) && hasData &&
        [score, deepPercent, lightPercent, remPercent, awakePercent].compactMap { $0 }.allSatisfy { (0...100).contains($0) } &&
        [dailyMinutes, mainMinutes, mainPeriodMinutes, napMinutes, awakeMinutes, awakeCount]
            .compactMap { $0 }.allSatisfy { (0...1_500).contains($0) }
    }
}

struct COROSTraining: Codable {
    static let earliestActivityDay = "1970-01-01"
    static let earliestSleepDay = "2018-01-01"
    static let sleepBatchDays = 90

    var scheduled: [COROSWorkout] = []
    var completed: [COROSWorkout] = []
    var sleep: [COROSSleep] = []
    var lastImport: Date? = nil
    // Inclusive dates already checked in COROS.
    var activityHistoryStart: String? = nil
    var activitySyncThrough: String? = nil
    var sleepHistoryStart: String? = nil
    var sleepSyncThrough: String? = nil

    init() {}

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        scheduled = try values.decode([COROSWorkout].self, forKey: .scheduled)
        completed = try values.decode([COROSWorkout].self, forKey: .completed)
        sleep = try values.decodeIfPresent([COROSSleep].self, forKey: .sleep) ?? []
        lastImport = try values.decodeIfPresent(Date.self, forKey: .lastImport)
        activityHistoryStart = try values.decodeIfPresent(String.self, forKey: .activityHistoryStart)
        activitySyncThrough = try values.decodeIfPresent(String.self, forKey: .activitySyncThrough)
        sleepHistoryStart = try values.decodeIfPresent(String.self, forKey: .sleepHistoryStart)
        sleepSyncThrough = try values.decodeIfPresent(String.self, forKey: .sleepSyncThrough)
    }

    var isValid: Bool {
        let syncDates = [activityHistoryStart, activitySyncThrough, sleepHistoryStart, sleepSyncThrough]
        return syncDates.compactMap { $0 }.allSatisfy(Plan.isDateKey) &&
        Set(sleep.map(\.id)).count == sleep.count && sleep.allSatisfy(\.isValid) &&
        [scheduled, completed].allSatisfy { workouts in
            Set(workouts.map(\.id)).count == workouts.count && workouts.allSatisfy(\.isValid)
        }
    }

    func sleepForTodayPage(on date: Date) -> COROSSleep? {
        // COROS uses the wake-up day for both sleep and overnight HRV.
        let key = Plan.key(date)
        return sleep.first { $0.date == key }
    }

    static func recentSyncRange(through date: Date, syncedThrough: String?) -> ClosedRange<String>? {
        let calendar = Calendar(identifier: .gregorian)
        let daysBack = syncedThrough == nil ? 29 : 6
        guard let start = calendar.date(byAdding: .day, value: -daysBack, to: date) else { return nil }
        let recentStart = Plan.key(start)
        return min(syncedThrough ?? recentStart, recentStart)...Plan.key(date)
    }

    static func previousActivityRange(before key: String) -> ClosedRange<String>? {
        guard key > earliestActivityDay, let boundary = Plan.date(forKey: key) else { return nil }
        let calendar = Calendar(identifier: .gregorian)
        // Allow for imported activities before the first COROS watch, in bounded queries.
        let yearsBack = key <= "2018-01-01" ? 10 : 1
        guard let end = calendar.date(byAdding: .day, value: -1, to: boundary),
              let start = calendar.date(byAdding: .year, value: -yearsBack, to: boundary) else { return nil }
        return max(earliestActivityDay, Plan.key(start))...Plan.key(end)
    }

    static func previousSleepRange(before key: String) -> ClosedRange<String>? {
        guard key > earliestSleepDay, let boundary = Plan.date(forKey: key) else { return nil }
        let calendar = Calendar(identifier: .gregorian)
        guard let end = calendar.date(byAdding: .day, value: -1, to: boundary),
              let start = calendar.date(byAdding: .day, value: -sleepBatchDays, to: boundary) else { return nil }
        return max(earliestSleepDay, Plan.key(start))...Plan.key(end)
    }

    static func splitDateRange(_ range: ClosedRange<String>)
        -> (older: ClosedRange<String>, newer: ClosedRange<String>)? {
        let calendar = Calendar(identifier: .gregorian)
        guard let start = Plan.date(forKey: range.lowerBound),
              let end = Plan.date(forKey: range.upperBound),
              let days = calendar.dateComponents([.day], from: start, to: end).day, days > 0,
              let midpoint = calendar.date(byAdding: .day, value: days / 2, to: start),
              let nextDay = calendar.date(byAdding: .day, value: 1, to: midpoint) else { return nil }
        return (range.lowerBound...Plan.key(midpoint), Plan.key(nextDay)...range.upperBound)
    }

    mutating func merge(schedule: [COROSWorkout]?, covering dateRange: ClosedRange<String>,
                        activities: [COROSWorkout]?, sleep incomingSleep: [COROSSleep]? = nil) {
        guard schedule != nil || activities != nil || incomingSleep != nil else { return }
        if let schedule {
            let previous = Dictionary(uniqueKeysWithValues: scheduled.map { ($0.id, $0) })
            scheduled.removeAll { dateRange.contains($0.date) }
            for var workout in schedule where dateRange.contains(workout.date) {
                if workout.scheduleSport == nil, let saved = previous[workout.id], saved.name == workout.name {
                    workout.scheduleSport = saved.scheduleSport
                }
                scheduled.append(workout)
            }
        }
        if let activities {
            var recent = Dictionary(uniqueKeysWithValues: completed.map { ($0.id, $0) })
            for activity in activities { recent[activity.id] = activity }
            completed = recent.values.sorted { ($0.date, $0.id) > ($1.date, $1.id) }
        }
        if let incomingSleep {
            var nights = Dictionary(uniqueKeysWithValues: sleep.map { ($0.date, $0) })
            for night in incomingSleep { nights[night.date] = night }
            sleep = nights.values.sorted { $0.date > $1.date }
        }
        lastImport = Date()
    }
}

struct RunningMileage {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        return calendar
    }

    let byDay: [String: Double]

    init(activities: [COROSWorkout]) {
        var totals: [String: Double] = [:]
        for activity in activities where activity.isRunning {
            guard let distance = activity.distanceKM, distance.isFinite, distance > 0 else { continue }
            totals[activity.date, default: 0] += distance
        }
        byDay = totals
    }

    func distance(in interval: DateInterval) -> Double {
        let start = Plan.key(interval.start)
        let end = Plan.key(interval.end)
        return byDay.reduce(0) { total, day in
            start <= day.key && day.key < end ? total + day.value : total
        }
    }
}

struct WellnessDay: Identifiable {
    let date: String
    let drinks: [DrinkEntry]
    let sleep: COROSSleep?
    let medication: DailyRecord?
    let workout: WorkoutCheckIn?
    let activities: [COROSWorkout]

    var id: String { date }
    var waterML: Int? { drinks.isEmpty ? nil : drinks.reduce(0) { $0 + $1.milliliters } }
    var medicationCheckIns: [CheckEntry] { medication?.entries.filter { $0.state != "pending" } ?? [] }
    var hasRecords: Bool {
        !drinks.isEmpty || sleep != nil || !medicationCheckIns.isEmpty || workout != nil ||
        !activities.isEmpty
    }
}

struct WellnessHistory {
    private let plan: Plan
    private let sleepByDate: [String: COROSSleep]
    private let activitiesByDate: [String: [COROSWorkout]]

    init(plan: Plan) {
        self.plan = plan
        sleepByDate = Dictionary(uniqueKeysWithValues: plan.corosTraining.sleep.map { ($0.date, $0) })
        activitiesByDate = Dictionary(grouping: plan.corosTraining.completed, by: \.date)
    }

    func recentDays(count: Int, endingOn date: Date = Date()) -> [WellnessDay] {
        guard count > 0 else { return [] }
        let calendar = Calendar(identifier: .gregorian)
        let end = calendar.startOfDay(for: date)
        return (0..<count).reversed().compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: end) else { return nil }
            return day(Plan.key(date))
        }
    }

    var recordedDays: [WellnessDay] {
        var dates = Set(plan.records.keys)
        dates.formUnion(plan.hydration.records.keys)
        dates.formUnion(plan.workoutCheckIns.keys)
        dates.formUnion(sleepByDate.keys)
        dates.formUnion(activitiesByDate.keys)
        return dates.sorted(by: >).map(day).filter(\.hasRecords)
    }

    private func day(_ date: String) -> WellnessDay {
        WellnessDay(date: date, drinks: plan.hydration.records[date, default: []],
                    sleep: sleepByDate[date], medication: plan.records[date],
                    workout: plan.workoutCheckIns[date], activities: activitiesByDate[date, default: []])
    }
}

struct WellnessSummary {
    let days: [WellnessDay]
    let waterGoal: Int

    var waterMinimum: Int? { amounts.min() }
    var waterMaximum: Int? { amounts.max() }
    var waterAverage: Int? { average(amounts) }
    var waterDays: Int { amounts.count }
    var goalDays: Int { amounts.filter { $0 >= waterGoal }.count }
    var sleepAverage: Int? { average(sleepMinutes) }
    var sleepDays: Int { sleepMinutes.count }
    var sleepScoreAverage: Int? { average(days.compactMap { $0.sleep?.score }) }

    private var amounts: [Int] { days.compactMap(\.waterML) }
    private var sleepMinutes: [Int] { days.compactMap { $0.sleep?.totalMinutes } }

    private func average(_ values: [Int]) -> Int? {
        guard !values.isEmpty else { return nil }
        return Int((Double(values.reduce(0, +)) / Double(values.count)).rounded())
    }
}

struct MileageSummary {
    let week: Double
    let month: Double
    let target: Int?

    init(plan: Plan, date: Date) {
        let calendar = RunningMileage.calendar
        let mileage = RunningMileage(activities: plan.corosTraining.completed)
        week = calendar.dateInterval(of: .weekOfYear, for: date).map { mileage.distance(in: $0) } ?? 0
        month = calendar.dateInterval(of: .month, for: date).map { mileage.distance(in: $0) } ?? 0
        target = plan.monthlyGoalKM
    }

    var goalText: String {
        guard let target else { return "設定月目標" }
        let remaining = Double(target) - month
        return remaining <= 0 ? "本月已達標" : String(format: "還差 %.1f km", ceil(remaining * 10) / 10)
    }
}

extension Plan {
    // Widget actions can arrive twice or after the recorded day has changed.
    mutating func finishTask(round: UUID, index: Int, key: String, now: Date) {
        guard Self.key(now) == key, let last = challenges.indices.last,
              challenges[last].id == round else { return }
        let day = challenges[last].day(on: now)
        guard challenges[last].checks[day]?.contains(index) != true else { return }
        challenges[last].toggle(index, day: day, now: now)
    }

    mutating func finishTraining(key: String, title: String, now: Date) {
        guard Self.key(now) == key, workoutArrangement(on: now).title == title else { return }
        setWorkoutCompleted(true, on: now, now: now)
    }
}
