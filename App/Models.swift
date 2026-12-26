import Foundation

struct Supplement: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = ""
    var brand = ""
    var dose = ""
    var category = "維生素"
    var time = "午餐後"
    var days = Array(0...6)
    var optional = true
    var enabled = true
    var note = ""
}
struct CheckEntry: Codable, Identifiable {
    var item: Supplement
    var state = "pending"
    var id: UUID { item.id }
}
struct DailyRecord: Codable, Identifiable {
    var date: String
    var workout: String
    var entries: [CheckEntry]
    var id: String { date }
}
struct WorkoutArrangement {
    let title: String
    let fromCOROS: Bool
    let sports: [WorkoutSport]
    var canCheckIn: Bool { fromCOROS || !title.hasPrefix("休息") }
}

struct Plan: Codable {
    static let otherCategory = "其他"
    static let defaultCategories = ["維生素", "礦物質", "脂肪酸", "護眼保健", "運動營養", otherCategory]

    var version = 1
    var workouts = Array(repeating: "休息", count: 7)
    var categories = Self.defaultCategories
    var supplements: [Supplement] = []
    var records: [String: DailyRecord] = [:]
    var workoutCheckIns: [String: WorkoutCheckIn] = [:]
    var templateImported = false
    var hydration = Hydration()
    var reminders = ReminderSettings()
    var bodyMeasurements: [BodyMeasurement] = []
    var healthReports = HealthReports()
    var inBodyReports = InBodyReports()
    var corosTraining = COROSTraining()
    var corosHealth = COROSHealth()
    var challenges: [Operation66] = []
    var races: [RunningRace] = []
    var monthlyGoalKM: Int?
    private enum LegacyGoal: String, CodingKey { case weeklyGoalKM }

    init() {}

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        version = try values.decode(Int.self, forKey: .version)
        workouts = try values.decode([String].self, forKey: .workouts)
        categories = try values.decode([String].self, forKey: .categories)
        supplements = try values.decode([Supplement].self, forKey: .supplements)
        records = try values.decode([String: DailyRecord].self, forKey: .records)
        workoutCheckIns = try values.decodeIfPresent([String: WorkoutCheckIn].self, forKey: .workoutCheckIns) ?? [:]
        templateImported = try values.decode(Bool.self, forKey: .templateImported)
        hydration = try values.decodeIfPresent(Hydration.self, forKey: .hydration) ?? Hydration()
        reminders = try values.decodeIfPresent(ReminderSettings.self, forKey: .reminders) ?? ReminderSettings()
        bodyMeasurements = try values.decodeIfPresent([BodyMeasurement].self, forKey: .bodyMeasurements) ?? []
        healthReports = try values.decodeIfPresent(HealthReports.self, forKey: .healthReports) ?? HealthReports()
        inBodyReports = try values.decodeIfPresent(InBodyReports.self, forKey: .inBodyReports) ?? InBodyReports()
        corosTraining = try values.decodeIfPresent(COROSTraining.self, forKey: .corosTraining) ?? COROSTraining()
        corosHealth = try values.decodeIfPresent(COROSHealth.self, forKey: .corosHealth) ?? COROSHealth()
        challenges = try values.decodeIfPresent([Operation66].self, forKey: .challenges) ?? []
        races = try values.decodeIfPresent([RunningRace].self, forKey: .races) ?? []
        monthlyGoalKM = try values.decodeIfPresent(Int.self, forKey: .monthlyGoalKM)
        if monthlyGoalKM == nil {
            let old = try decoder.container(keyedBy: LegacyGoal.self)
            if let weekly = try old.decodeIfPresent(Int.self, forKey: .weeklyGoalKM) {
                // Preserve invalid values as invalid; never multiply untrusted large numbers.
                monthlyGoalKM = (1...1000).contains(weekly) ? weekly * 4 : -1
            }
        }
    }

    static var template: Plan {
        var p = Plan()
        p.workouts = ["健身", "跑步", "跑步", "健身", "休息", "休息", "跑步"]
        p.supplements = [
            Supplement(name: "B 群", brand: "Micro Ingredients", dose: "1 顆", category: "維生素", days: [0,3], note: "含 B6 10 mg；非必要。避免與含 B6 的速攻藍莓同日服用。體檢前詢問生物素停用時間。"),
            Supplement(name: "維生素 C", brand: "Solaray", dose: "500 mg", category: "維生素", note: "蔬果攝取不足時考慮。"),
            Supplement(name: "速攻藍莓", brand: "DHC", dose: "2 粒", category: "護眼保健", days: [1,2,4,5,6], note: "含 B6；選擇性補充。"),
            Supplement(name: "魚油", brand: "LOVITA", dose: "1 顆", category: "脂肪酸", time: "晚餐後", note: "依吃魚頻率及瓶身標示調整。"),
            Supplement(name: "D3＋K2", brand: "威德", dose: "1 顆", category: "維生素", time: "晚餐後", note: "依實際瓶身劑量及用藥情況確認。"),
            Supplement(name: "甘胺酸鎂", brand: "NOW Foods", dose: "100 mg", category: "礦物質", time: "睡前", note: "視飲食與耐受度補充。"),
            Supplement(name: "甘胺酸鋅", brand: "NOW Foods", dose: "30 mg", category: "礦物質", days: [5], enabled: false, note: "高劑量，預設停用；有明確需求再評估，不必為消耗庫存而服用。"),
            Supplement(name: "一水合肌酸", dose: "3 g", category: "運動營養", time: "晚餐後", optional: false, enabled: false, note: "體檢及腎功能評估後才啟用。")
        ]
        p.templateImported = true
        return p
    }
    static func key(_ date: Date) -> String {
        dateKeyFormatter().string(from: date)
    }

    static func displayDate(_ date: Date) -> String { displayDate(key(date)) }

    static func displayDate(_ key: String) -> String {
        key.replacingOccurrences(of: "-", with: "/")
    }

    static func date(forKey key: String) -> Date? {
        let formatter = dateKeyFormatter()
        guard let date = formatter.date(from: key), formatter.string(from: date) == key else { return nil }
        return date
    }

    // The repository validates every record on every write, including widget taps.
    // Check Gregorian civil dates without allocating a DateFormatter for each row.
    static func isDateKey(_ key: String) -> Bool {
        guard key.utf8.count == 10 else { return false }
        var year = 0, month = 0, day = 0
        for (index, byte) in key.utf8.enumerated() {
            if index == 4 || index == 7 {
                guard byte == 45 else { return false }
                continue
            }
            guard (48...57).contains(byte) else { return false }
            let digit = Int(byte) - 48
            if index < 4 { year = year * 10 + digit }
            else if index < 7 { month = month * 10 + digit }
            else { day = day * 10 + digit }
        }
        guard year > 0, (1...12).contains(month), day > 0 else { return false }
        switch month {
        case 2:
            let leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
            return day <= (leap ? 29 : 28)
        case 4, 6, 9, 11: return day <= 30
        default: return day <= 31
        }
    }

    private static func dateKeyFormatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }
    static func weekday(_ date: Date) -> Int { (Calendar(identifier: .gregorian).component(.weekday, from: date)+5)%7 }

    static func weekDates(containing date: Date) -> [Date] {
        let calendar = Calendar(identifier: .gregorian)
        let start = calendar.startOfDay(for: date)
        let weekday = Self.weekday(start)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0 - weekday, to: start) }
    }
    func record(_ date: Date) -> DailyRecord {
        let key = Self.key(date)
        if let r = records[key] { return r }
        let day = Self.weekday(date)
        return DailyRecord(date: key, workout: workouts[day], entries: supplements.filter { $0.enabled && $0.days.contains(day) }.map { CheckEntry(item: $0) })
    }

    static func hasRun(_ activities: [COROSWorkout], day key: String) -> Bool {
        key <= Self.key(Date()) && activities.contains {
            $0.date == key && $0.isRunning && (($0.distanceKM ?? 0) > 0 || ($0.durationSeconds ?? 0) > 0)
        }
    }

    func hasSyncedRun(on date: Date) -> Bool {
        Self.hasRun(corosTraining.completed, day: Self.key(date))
    }

    func didCompleteWorkout(on date: Date) -> Bool {
        workoutCheckIns[Self.key(date)] != nil || hasSyncedRun(on:date)
    }

    func workoutArrangement(on date: Date, useRecordedLocal: Bool = true) -> WorkoutArrangement {
        let key = Self.key(date)
        let scheduled = corosTraining.scheduled.filter { $0.date == key }
        if !scheduled.isEmpty {
            var seen = Set<WorkoutSport>()
            let sports = scheduled.map { $0.scheduleSport ?? WorkoutSport(name: $0.name) ?? .other }
                .filter { seen.insert($0).inserted }
            return WorkoutArrangement(title: scheduled.map(\.name).joined(separator: "、"), fromCOROS: true, sports: sports)
        }
        let recorded = useRecordedLocal ? records[key]?.workout : nil
        let local = (recorded ?? workouts[Self.weekday(date)]).trimmingCharacters(in: .whitespacesAndNewlines)
        let title = local.isEmpty ? "休息" : local
        return WorkoutArrangement(title: title, fromCOROS: false, sports: [WorkoutSport(name: title) ?? .other])
    }

    mutating func setWorkoutCompleted(_ completed: Bool, on date: Date, now: Date = Date()) {
        let key = Self.key(date)
        guard key <= Self.key(now) else { return }
        if completed {
            let arrangement = workoutArrangement(on: date)
            guard workoutCheckIns[key] == nil, arrangement.canCheckIn else { return }
            workoutCheckIns[key] = WorkoutCheckIn(title: arrangement.title, completedAt: now)
        } else {
            workoutCheckIns.removeValue(forKey: key)
        }
    }
    mutating func mark(_ date: Date, id: UUID, state: String) {
        guard ["pending", "taken", "skipped"].contains(state) else { return }
        var r = record(date)
        guard let i = r.entries.firstIndex(where: {$0.id == id}) else { return }
        r.entries[i].state = state; records[r.date] = r
    }
    mutating func markPendingAsTaken(_ date: Date, id: UUID) {
        var record = record(date)
        guard let index = record.entries.firstIndex(where: { $0.id == id && $0.state == "pending" }) else { return }
        record.entries[index].state = "taken"
        records[record.date] = record
    }
    mutating func refreshToday(_ date: Date = Date()) {
        let k = Self.key(date)
        guard let old = records.removeValue(forKey: k) else { return }
        var r = record(date)
        for i in r.entries.indices {
            if let previous = old.entries.first(where: {$0.id == r.entries[i].id}), previous.state != "pending" { r.entries[i] = previous }
        }
        // Keep completed entries even after disabling/removing the plan item.
        r.entries += old.entries.filter { e in e.state != "pending" && !r.entries.contains(where: {$0.id == e.id}) }
        records[k] = r
    }

    var customCategories: [String] {
        categories.filter { !Self.defaultCategories.contains($0) }
    }

    func categoryDestinations(excluding category: String) -> [String] {
        let remaining = categories.filter { $0 != category }
        return remaining.isEmpty ? [Self.otherCategory] : remaining
    }

    mutating func removeCustomCategory(_ category: String, movingTo destination: String?,
                                       on date: Date = Date()) throws {
        guard let categoryIndex = categories.firstIndex(of: category),
              !Self.defaultCategories.contains(category) else {
            throw CategoryRemovalError.unavailable
        }
        let assigned = supplements.indices.filter { supplements[$0].category == category }
        if !assigned.isEmpty {
            guard let destination, categoryDestinations(excluding: category).contains(destination) else {
                throw CategoryRemovalError.destinationRequired
            }
            for index in assigned { supplements[index].category = destination }
        }
        categories.remove(at: categoryIndex)
        if categories.isEmpty { categories.append(Self.otherCategory) }
        if !assigned.isEmpty { refreshToday(date) }
    }

    func csv() -> String {
        func q(_ s: String) -> String { let safe = ["=", "+", "-", "@", "\t", "\r"].contains(String(s.prefix(1))) ? "'" + s : s; return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var lines = ["日期,運動,保健品,品牌,分類,劑量,時段,狀態"]
        for r in records.values.sorted(by: {$0.date < $1.date}) {
            for e in r.entries { lines.append([r.date,r.workout,e.item.name,e.item.brand,e.item.category,e.item.dose,e.item.time,["taken":"已服用","skipped":"略過","pending":"未打卡"][e.state] ?? e.state].map(q).joined(separator: ",")) }
        }
        return "\u{FEFF}" + lines.joined(separator: "\r\n")
    }
}

enum CategoryRemovalError: LocalizedError {
    case unavailable
    case destinationRequired

    var errorDescription: String? {
        switch self {
        case .unavailable: "這個自訂分類已無法刪除。"
        case .destinationRequired: "請選擇要將保健品移到的分類。"
        }
    }
}

extension Plan {
    var isValid: Bool {
        guard version == 1, workouts.count == 7, Set(categories).count == categories.count, Set(supplements.map(\.id)).count == supplements.count else { return false }
        guard supplements.allSatisfy({ s in !s.name.isEmpty && categories.contains(s.category) && s.days.allSatisfy{ (0...6).contains($0) } }) else { return false }
        if let monthlyGoalKM, !(1...4000).contains(monthlyGoalKM) { return false }
        guard races.allSatisfy(\.isValid), Set(races.map(\.id)).count == races.count else { return false }
        guard challenges.allSatisfy(\.isValid), Set(challenges.map(\.id)).count == challenges.count else { return false }
        guard corosHealth.isValid, hydration.isValid, reminders.isValid, healthReports.isValid, inBodyReports.isValid else { return false }
        guard Set(bodyMeasurements.map(\.id)).count == bodyMeasurements.count,
              bodyMeasurements.allSatisfy(\.isValid), corosTraining.isValid else { return false }
        guard workoutCheckIns.allSatisfy({ key, checkIn in
            Self.isDateKey(key) && !checkIn.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) else { return false }
        return records.allSatisfy { key, r in Self.isDateKey(key) && key == r.date && Set(r.entries.map(\.id)).count == r.entries.count && r.entries.allSatisfy { ["pending", "taken", "skipped"].contains($0.state) } }
    }
}

enum RitualDestination: String, Hashable {
    case today, water, races, challenge, mileage, health

    var url: URL { URL(string: "dailyritual://\(rawValue)")! }

    init?(url: URL) {
        guard url.scheme == "dailyritual", let host = url.host else { return nil }
        self.init(rawValue: host)
    }
}

// MARK: - Hydration

enum DrinkIcon: String, Codable, CaseIterable, Hashable {
    case water, cup, bottle, soyMilk, hotDrink, juice

    var title: String {
        switch self {
        case .water: "水滴"
        case .cup: "水杯"
        case .bottle: "水壺"
        case .soyMilk: "豆漿"
        case .hotDrink: "熱飲"
        case .juice: "果汁"
        }
    }

    var symbol: String {
        switch self {
        case .water: "drop.fill"
        case .cup: "mug.fill"
        case .bottle: "waterbottle.fill"
        case .soyMilk: "leaf.fill"
        case .hotDrink: "cup.and.saucer.fill"
        case .juice: "wineglass.fill"
        }
    }

    static func suggested(for name: String) -> Self {
        switch name {
        case let name where name.contains("豆漿"): .soyMilk
        case let name where name.contains("水壺") || name.contains("水瓶"): .bottle
        case let name where name.contains("水杯"): .cup
        default: .water
        }
    }
}

struct DrinkPreset: Codable, Equatable, Identifiable {
    static let volumeRange = 1...10_000
    var id = UUID()
    var name: String
    var milliliters: Int
    var icon: DrinkIcon? = nil

    var displayIcon: DrinkIcon { icon ?? .suggested(for: name) }

    var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && Self.volumeRange.contains(milliliters)
    }
}

struct DrinkEntry: Codable, Equatable, Identifiable {
    var id = UUID()
    var time: Date
    var name: String
    var milliliters: Int
    var icon: DrinkIcon? = nil
    var healthShortcutSynced: Bool? = nil

    var displayIcon: DrinkIcon { icon ?? .suggested(for: name) }
}

struct HealthWaterRecord: Identifiable {
    let day: String
    let entry: DrinkEntry

    var id: String { "\(day)/\(entry.id.uuidString)" }
}

struct Hydration: Codable {
    static let goalRange = 1...20_000
    static let defaultDailyGoal = 2_000
    var presets = [
        // Stable IDs let a legacy file be reloaded before its first write.
        DrinkPreset(id: UUID(uuidString: "296F3549-916F-4258-B12E-A18FD9F5FC27")!, name: "水杯", milliliters: 250),
        DrinkPreset(id: UUID(uuidString: "CE15856A-D10D-4D39-AC3E-466019B28826")!, name: "豆漿", milliliters: 300)
    ]
    var records: [String: [DrinkEntry]] = [:]
    var dailyGoal = Self.defaultDailyGoal
    var healthShortcutSince: Date?

    init() {}

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        presets = try values.decode([DrinkPreset].self, forKey: .presets)
        records = try values.decode([String: [DrinkEntry]].self, forKey: .records)
        dailyGoal = try values.decodeIfPresent(Int.self, forKey: .dailyGoal) ?? dailyGoal
        healthShortcutSince = try values.decodeIfPresent(Date.self, forKey: .healthShortcutSince)
    }

    func entries(on date: Date) -> [DrinkEntry] {
        records[Plan.key(date), default: []]
    }

    func total(on date: Date) -> Int {
        entries(on: date).reduce(0) { $0 + $1.milliliters }
    }

    @discardableResult
    mutating func log(presetID: UUID, on date: Date = Date()) -> Bool {
        guard let preset = presets.first(where: { $0.id == presetID }) else { return false }
        let entry = DrinkEntry(time: date, name: preset.name, milliliters: preset.milliliters, icon: preset.displayIcon)
        records[Plan.key(date), default: []].append(entry)
        return true
    }

    mutating func remove(entryID: UUID, on date: Date) {
        let key = Plan.key(date)
        records[key]?.removeAll { $0.id == entryID }
        if records[key]?.isEmpty == true { records.removeValue(forKey: key) }
    }

    // Only new samples are eligible by default. Replaying a saved UUID must
    // never create a second sample, even after a widget reload or a restore.
    func directWaterBatch(since: Date, exported: Set<String>) -> [DrinkEntry] {
        var seen = Set<UUID>()
        var batch: [DrinkEntry] = []
        for entry in records.values.joined() {
            guard entry.time >= since, entry.healthShortcutSynced != true,
                  !exported.contains(entry.id.uuidString), seen.insert(entry.id).inserted else { continue }
            batch.append(entry)
            if batch.count == 200 { break }
        }
        return batch
    }

    var pendingHealthWater: [HealthWaterRecord] {
        guard let healthShortcutSince else { return [] }
        return records.flatMap { day, entries in
            entries.filter { $0.time >= healthShortcutSince && $0.healthShortcutSynced != true }
                .map { HealthWaterRecord(day: day, entry: $0) }
        }
        .sorted { ($0.entry.time, $0.id) < ($1.entry.time, $1.id) }
    }

    func healthWaterRecord(id: String) -> HealthWaterRecord? {
        let parts = id.split(separator: "/", maxSplits: 1)
        guard parts.count == 2, let uuid = UUID(uuidString: String(parts[1])) else {
            return nil
        }
        let day = String(parts[0])
        guard let entry = records[day]?.first(where: { $0.id == uuid }) else {
            return nil
        }
        return HealthWaterRecord(day: day, entry: entry)
    }

    @discardableResult
    mutating func confirmHealthWater(id: String) -> Bool {
        guard let record = healthWaterRecord(id: id),
              let index = records[record.day]?.firstIndex(where: { $0.id == record.entry.id }) else { return false }
        records[record.day]?[index].healthShortcutSynced = true
        return true
    }

    var isValid: Bool {
        Self.goalRange.contains(dailyGoal) &&
        Set(presets.map(\.id)).count == presets.count && presets.allSatisfy(\.isValid) &&
        records.allSatisfy { key, entries in
            Plan.isDateKey(key) && Set(entries.map(\.id)).count == entries.count &&
            entries.allSatisfy { !$0.name.isEmpty && DrinkPreset.volumeRange.contains($0.milliliters) }
        }
    }
}

// MARK: - Reminders

struct ReminderTime: Codable, Equatable, Identifiable {
    var id = UUID()
    var hour: Int
    var minute = 0
    var enabled = false

    var isValid: Bool { (0...23).contains(hour) && (0...59).contains(minute) }
}

struct ReminderSettings: Codable {
    static let maxWaterTimes = 12
    var breakfast = ReminderTime(hour: 8)
    var lunch = ReminderTime(hour: 12)
    var dinner = ReminderTime(hour: 19)
    var bedtime = ReminderTime(hour: 22)
    var workout = ReminderTime(hour: 18)
    var water = [ReminderTime(id: UUID(uuidString: "BAF13772-A6BD-4AEE-8592-069CBE1AF0B2")!, hour: 10)]

    var isValid: Bool {
        [breakfast, lunch, dinner, bedtime, workout].allSatisfy(\.isValid) &&
        water.count <= Self.maxWaterTimes &&
        Set(water.map(\.id)).count == water.count && water.allSatisfy(\.isValid)
    }
}

struct ReminderRequest: Equatable {
    static let prefix = "dailyritual.reminder."
    var key: String
    var hour: Int
    var minute: Int
    var weekday: Int? = nil
    var title: String
    var message: String
    var destination: RitualDestination

    var identifier: String { Self.prefix + key }
}

extension Plan {
    var reminderRequests: [ReminderRequest] {
        let meals: [(String, String, ReminderTime)] = [
            ("breakfast", "早餐", reminders.breakfast),
            ("lunch", "午餐", reminders.lunch),
            ("dinner", "晚餐", reminders.dinner),
            ("bedtime", "睡前", reminders.bedtime)
        ]
        var requests = meals.filter { $0.2.enabled }.map { key, name, time in
            ReminderRequest(key: key, hour: time.hour, minute: time.minute, title: "\(name)提醒",
                            message: "有安排服用的品項時，記得服用並打卡。", destination: .today)
        }

        var waterTimes = Set<Int>()
        for time in reminders.water where time.enabled {
            let minutes = time.hour * 60 + time.minute
            guard waterTimes.insert(minutes).inserted else { continue }
            requests.append(ReminderRequest(key: "water.\(minutes)", hour: time.hour, minute: time.minute,
                                            title: "喝水時間", message: "喝點水，順手記下這次的飲水量。", destination: .water))
        }

        if reminders.workout.enabled {
            for (index, name) in workouts.enumerated() {
                let workout = name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !workout.isEmpty, !workout.hasPrefix("休息") else { continue }
                // The plan starts on Monday. Calendar notification weekdays start on Sunday.
                let weekday = (index + 1) % 7 + 1
                requests.append(ReminderRequest(key: "workout.\(weekday)", hour: reminders.workout.hour,
                                                minute: reminders.workout.minute, weekday: weekday,
                                                title: "運動時間", message: "今天安排了\(workout)。", destination: .today))
            }
        }
        return requests
    }
}
