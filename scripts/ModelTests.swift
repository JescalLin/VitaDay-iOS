import Foundation
@main struct ModelTests {
    static func main() throws {
        var p = Plan.template
        precondition(p.isValid)
        let f = DateFormatter(); f.locale = Locale(identifier:"en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let monday = f.date(from:"2026-11-30")!
        let saturday = f.date(from:"2026-12-05")!
        precondition(Plan.weekday(monday) == 0 && Plan.weekday(saturday) == 5)
        let r = p.record(monday)
        precondition(r.workout == "健身" && r.entries.contains{$0.item.name == "B 群"})
        precondition(!r.entries.contains{$0.item.name == "速攻藍莓" || $0.item.name.contains("肌酸") || $0.item.name.contains("鋅")})
        let s = r.entries[0].item
        p.mark(monday, id: s.id, state: "taken")
        p.supplements.removeAll{$0.id == s.id}; p.refreshToday(monday)
        precondition(p.record(monday).entries.first{$0.id == s.id}?.state == "taken")
        precondition(p.csv().contains("已服用"))
        let data = try JSONEncoder().encode(p)
        let decoded = try JSONDecoder().decode(Plan.self, from: data)
        precondition(decoded.isValid && decoded.record(monday).entries.first{$0.id == s.id}?.state == "taken")
        try testHydrationAndLegacyBackup(p, monday: monday, saturday: saturday)
        try testHealthWaterShortcuts(start: monday)
        try testCustomCategoryRemoval(today: monday)
        testReminders()
        testWidgetMedication(monday: monday)
        try testWellnessBackupsAndCOROS()
        try testCOROSSleepSync()
        try testWorkoutCheckInsAndHistory(today: monday)
        try testHealthReports()
        try testInBodyReports()
        testRunningMileageAndHistoryRanges(today: monday)
        try testAutomaticBackups(start: monday)
        print("Model tests passed")
    }

    private static func testHydrationAndLegacyBackup(_ plan: Plan, monday: Date, saturday: Date) throws {
        let data = try JSONEncoder().encode(plan)
        var legacy = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        legacy.removeValue(forKey: "hydration")
        legacy.removeValue(forKey: "reminders")
        legacy.removeValue(forKey: "bodyMeasurements")
        legacy.removeValue(forKey: "healthReports")
        legacy.removeValue(forKey: "inBodyReports")
        legacy.removeValue(forKey: "corosTraining")
        legacy.removeValue(forKey: "workoutCheckIns")
        let legacyData = try JSONSerialization.data(withJSONObject: legacy)
        var restored = try JSONDecoder().decode(Plan.self, from: legacyData)
        let readAgain = try JSONDecoder().decode(Plan.self, from: legacyData)
        precondition(restored.isValid && Set(restored.records.keys) == Set(plan.records.keys))
        precondition(restored.hydration.presets == readAgain.hydration.presets)
        precondition(restored.reminders.water == readAgain.reminders.water)
        precondition(restored.reminderRequests.isEmpty)
        precondition(restored.bodyMeasurements.isEmpty && restored.corosTraining.completed.isEmpty)
        precondition(restored.healthReports.results.isEmpty && restored.healthReports.customItems.isEmpty)
        precondition(restored.inBodyReports.results.isEmpty && restored.inBodyReports.customItems.isEmpty)
        precondition(restored.workoutCheckIns.isEmpty)
        precondition(restored.hydration.dailyGoal == Hydration.defaultDailyGoal)

        let soy = restored.hydration.presets[1]
        precondition(soy.icon == nil && soy.displayIcon == .soyMilk)
        precondition(DrinkIcon.suggested(for: "運動水壺") == .bottle)
        precondition(restored.hydration.log(presetID: soy.id, on: monday))
        restored.hydration.presets[1].milliliters = 350
        restored.hydration.presets[1].icon = .cup
        precondition(restored.hydration.log(presetID: soy.id, on: monday))
        restored.hydration.presets.remove(at: 1)
        precondition(!restored.hydration.log(presetID: soy.id, on: monday))
        precondition(restored.hydration.total(on: monday) == 650)
        precondition(restored.hydration.total(on: saturday) == 0)
        precondition(restored.hydration.entries(on: monday).first?.name == "豆漿")
        let backup = try JSONEncoder().encode(restored)
        let copy = try JSONDecoder().decode(Plan.self, from: backup)
        precondition(copy.hydration.total(on: monday) == 650 && copy.isValid)
        precondition(copy.hydration.entries(on: monday).map(\.displayIcon) == [.soyMilk, .cup])
        let entryID = restored.hydration.entries(on: monday)[0].id
        restored.hydration.remove(entryID: entryID, on: monday)
        precondition(restored.hydration.total(on: monday) == 350)
    }

    private static func testCustomCategoryRemoval(today: Date) throws {
        var plan = Plan()
        plan.categories += ["運動日", "空白分類"]
        let taken = Supplement(name: "魚油", category: "運動日")
        let pending = Supplement(name: "維生素 D", category: "運動日")
        plan.supplements = [taken, pending]
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: today)!
        plan.mark(yesterday, id: taken.id, state: "taken")
        plan.mark(today, id: taken.id, state: "taken")
        precondition(plan.customCategories == ["運動日", "空白分類"])

        try plan.removeCustomCategory("空白分類", movingTo: nil, on: today)
        do {
            try plan.removeCustomCategory("運動日", movingTo: nil, on: today)
            preconditionFailure("Removing a category with supplements requires a destination")
        } catch CategoryRemovalError.destinationRequired {}
        precondition(plan.categories.contains("運動日") && plan.supplements == [taken, pending])

        try plan.removeCustomCategory("運動日", movingTo: Plan.otherCategory, on: today)
        precondition(plan.isValid && plan.customCategories.isEmpty)
        precondition(plan.supplements.map(\.id) == [taken.id, pending.id])
        precondition(plan.supplements.allSatisfy { $0.category == Plan.otherCategory })
        precondition(plan.record(today).entries.first { $0.id == taken.id }?.state == "taken")
        precondition(plan.record(today).entries.first { $0.id == pending.id }?.item.category == Plan.otherCategory)
        precondition(plan.record(yesterday).entries.first { $0.id == taken.id }?.item.category == "運動日")
        do {
            try plan.removeCustomCategory(Plan.otherCategory, movingTo: "維生素", on: today)
            preconditionFailure("A built-in category cannot be removed here")
        } catch CategoryRemovalError.unavailable {}

        var legacy = Plan()
        legacy.categories = ["運動日"]
        legacy.supplements = [taken]
        try legacy.removeCustomCategory("運動日", movingTo: Plan.otherCategory, on: today)
        precondition(legacy.isValid && legacy.categories == [Plan.otherCategory])
        precondition(legacy.supplements.first?.category == Plan.otherCategory)
    }

    private static func testReminders() {
        var plan = Plan()
        plan.reminders.breakfast.enabled = true
        plan.reminders.lunch = ReminderTime(hour: 13, minute: 30, enabled: true)
        plan.reminders.dinner.enabled = true
        plan.reminders.bedtime.enabled = true
        plan.reminders.water = [ReminderTime(hour: 11, enabled: true), ReminderTime(hour: 11, enabled: true)]
        plan.reminders.workout.enabled = true
        plan.workouts = ["健身", " ", "休息", "休息日", "", "休息", "跑步"]

        let requests = plan.reminderRequests
        precondition(requests.count == 7)
        precondition(requests.contains { $0.key == "lunch" && $0.hour == 13 && $0.minute == 30 && $0.weekday == nil })
        precondition(requests.filter { $0.destination == .water }.count == 1)
        precondition(requests.filter { $0.key.hasPrefix("workout.") }.compactMap(\.weekday) == [2, 1])
        plan.reminders.workout.enabled = false
        precondition(plan.reminderRequests.count == 5)
        plan.reminders.bedtime.hour = 24
        precondition(!plan.isValid)
    }

    private static func testHealthWaterShortcuts(start: Date) throws {
        var hydration = Hydration()
        let cup = hydration.presets[0]
        let soy = hydration.presets[1]
        precondition(hydration.log(presetID: cup.id, on: start.addingTimeInterval(-1)))
        precondition(hydration.log(presetID: cup.id, on: start))
        precondition(hydration.log(presetID: soy.id, on: start.addingTimeInterval(60)))
        precondition(hydration.pendingHealthWater.isEmpty)

        hydration.healthShortcutSince = start
        let pending = hydration.pendingHealthWater
        precondition(pending.map { $0.entry.milliliters } == [cup.milliliters, soy.milliliters])
        precondition(pending.first?.entry.time == start)
        precondition(hydration.confirmHealthWater(id: pending[0].id))
        precondition(hydration.confirmHealthWater(id: pending[0].id))
        precondition(!hydration.confirmHealthWater(id: "missing"))

        let data = try JSONEncoder().encode(hydration)
        var restored = try JSONDecoder().decode(Hydration.self, from: data)
        precondition(restored.pendingHealthWater.map(\.id) == [pending[1].id])
        restored.healthShortcutSince = nil
        precondition(restored.pendingHealthWater.isEmpty)
        restored.healthShortcutSince = start
        precondition(restored.pendingHealthWater.map(\.id) == [pending[1].id])
    }

    private static func testWidgetMedication(monday: Date) {
        var plan = Plan.template
        let entries = plan.record(monday).entries
        let taken = entries[0].id
        let skipped = entries[1].id
        plan.mark(monday, id: skipped, state: "skipped")
        plan.markPendingAsTaken(monday, id: taken)
        plan.markPendingAsTaken(monday, id: taken)
        plan.markPendingAsTaken(monday, id: skipped)
        let final = plan.record(monday).entries
        precondition(final.filter { $0.state == "taken" }.map(\.id) == [taken])
        precondition(final.first { $0.id == skipped }?.state == "skipped")
    }

    private static func testWellnessBackupsAndCOROS() throws {
        let schedule = try COROSResponses.schedule("""
            Training Schedule
            ========================

            2026-12-09
            Long run
            Plan ID: 123
            idInPlan: 2
            Distance: 13.50 km
            Estimated Time: 1:35:00

            2026-12-10
            Easy run
            idInPlan: 3
            Sport Type: running
            Estimated Time: 36:15

            Use Plan ID with queryTrainingPlanDetails.
            """)
        let page = try COROSResponses.activityPage("""
            Sport Records — 2026-12-04 to 2026-12-08 (1 records)
            ========================

            1. Outdoor Run — 2026-12-07
               Duration: 53:00 | Distance: 6.01 km
               LabelId: 12345 | SportType: 100
            """)
        let activities = page.activities
        precondition(schedule.count == 2 && schedule[0].workout.distanceKM == 13.5 && schedule[0].workout.durationSeconds == 5_700)
        precondition(schedule[0].planID == "123" && schedule[0].scheduledID == "2")
        precondition(schedule[1].workout.durationSeconds == 2_175 && schedule[1].workout.scheduleSport == .running)
        let sports = COROSResponses.planCourseSports("""
            Day 4 - 2026-12-09
            Course JSON: {"courseName":"Tempo","sportType":4}
            Course JSON: {"courseName":"E 1H","sportType":1}
            Day 5 - 2026-12-10
            Course JSON: {"courseName":"Tempo","sportType":2}
            """)
        precondition(sports[.init(date: "2026-12-09", name: "Tempo")] == .strength)
        precondition(sports[.init(date: "2026-12-09", name: "E 1H")] == .running)
        precondition(sports[.init(date: "2026-12-10", name: "Tempo")] == .cycling)
        precondition(COROSResponses.scheduledCourseSport("""
            Course JSON: {"courseName":"Session 5","sportType":3}
            """) == .swimming)
        precondition(activities.count == 1 && activities[0].distanceKM == 6.01 && activities[0].durationSeconds == 3_180)
        precondition(activities[0].sportType == 100 && activities[0].isRunning && !page.hasMore)
        let rest = try COROSResponses.schedule("\"No training schedule found.\"")
        let noActivities = try COROSResponses.activityPage("No sport records found from 2026-12-08 to 2026-12-08.").activities
        precondition(rest.isEmpty && noActivities.isEmpty)
        let partialPage = try COROSResponses.activityPage("""
            Sport Records (2 records)
            1. Sport(102) — 2025-03-15
               Duration: 33:00 | Distance: 4.50 km
               LabelId: 98765 | SportType: 102
            """)
        precondition(partialPage.hasMore && partialPage.activities.first?.isRunning == true)

        var plan = Plan()
        plan.bodyMeasurements = [BodyMeasurement(heightCM: 170.5), BodyMeasurement(weightKG: 61.2)]
        plan.hydration.dailyGoal = 2_350
        for _ in 0..<2 {
            plan.corosTraining.merge(schedule: schedule.map(\.workout), covering: "2026-12-09"..."2026-12-10", activities: activities)
        }
        var updatedActivity = activities[0]
        updatedActivity.distanceKM = 6.25
        plan.corosTraining.merge(schedule: nil, covering: "2026-12-07"..."2026-12-07", activities: [updatedActivity])
        plan.corosTraining.merge(schedule: rest.map(\.workout), covering: "2026-12-09"..."2026-12-09", activities: noActivities)
        var withoutDetails = schedule[1].workout
        withoutDetails.scheduleSport = nil
        plan.corosTraining.merge(schedule: [withoutDetails], covering: "2026-12-10"..."2026-12-10", activities: nil)
        plan.corosTraining.activityHistoryStart = "2025-12-04"
        plan.corosTraining.activitySyncThrough = "2026-12-08"
        let copy = try JSONDecoder().decode(Plan.self, from: JSONEncoder().encode(plan))
        precondition(copy.isValid && copy.hydration.dailyGoal == 2_350)
        precondition(copy.bodyMeasurements.compactMap(\.heightCM) == [170.5])
        precondition(copy.bodyMeasurements.compactMap(\.weightKG) == [61.2])
        precondition(copy.corosTraining.scheduled.map(\.date) == ["2026-12-10"])
        precondition(copy.corosTraining.scheduled.first?.scheduleSport == .running)
        precondition(copy.corosTraining.completed.count == 1)
        precondition(RunningMileage(activities: copy.corosTraining.completed).byDay["2026-12-07"] == 6.25)
        precondition(copy.corosTraining.activityHistoryStart == "2025-12-04")
        precondition(copy.corosTraining.activitySyncThrough == "2026-12-08")

        var legacyHydration = try JSONSerialization.jsonObject(with: JSONEncoder().encode(copy.hydration)) as! [String: Any]
        legacyHydration.removeValue(forKey: "dailyGoal")
        let old = try JSONDecoder().decode(Hydration.self, from: JSONSerialization.data(withJSONObject: legacyHydration))
        precondition(old.isValid && old.dailyGoal == Hydration.defaultDailyGoal && old.presets == copy.hydration.presets)
    }

    private static func testCOROSSleepSync() throws {
        let response = """
        Sleep Overview
        ========================
        Note: each record below is dated by its wake-up day.

        2026-12-08
        Sleep Score: 0
        Sleep detail for this day is not available yet.

        2026-12-09
        Sleep Score: 82
        Daily Sleep: 7h 45min (incl. naps)
        Main Sleep (asleep): 7h 30min
        Main Sleep Period (incl. awake): 7h 50min
        Deep Sleep Ratio: 24%
        Light Sleep Ratio: 42%
        REM Ratio: 29%
        Awake Ratio: 5%
        Awake Time: 20 min
        Awake Count: 2 times
        Main Sleep Window: 2026-12-08 23:05 - 2026-12-09 06:55
        Naps Total: 15 min

        2026-12-10
        Sleep Score: 0
        Daily Sleep: 18 min (incl. naps)
        Naps Total (asleep): 18 min
        Nap Window: 2026-12-10 12:00 - 2026-12-10 12:18
        """
        let wrapped = String(decoding: try JSONEncoder().encode(response), as: UTF8.self)
        let nights = try COROSResponses.sleep(wrapped)
        precondition(nights.map(\.date) == ["2026-12-09", "2026-12-10"])
        precondition(nights[0].score == 82 && nights[0].dailyMinutes == 465 && nights[0].mainMinutes == 450)
        precondition(nights[0].awakeMinutes == 20 && nights[0].napMinutes == 15)
        precondition(nights[0].mainPeriodMinutes == 470 && nights[0].awakeCount == 2 && nights[0].awakePercent == 5)
        precondition(nights[0].deepPercent == 24 && nights[0].lightPercent == 42 && nights[0].remPercent == 29)
        precondition(nights[0].mainWindow == "2026-12-08 23:05 - 2026-12-09 06:55")
        precondition(nights[1].score == nil && nights[1].mainMinutes == nil && nights[1].napMinutes == 18)
        precondition(nights[1].napWindows == ["2026-12-10 12:00 - 2026-12-10 12:18"])
        precondition(COROSSleep(date: "2026-12-10", mainMinutes: 420, napMinutes: 18).totalMinutes == 438)
        precondition(COROSSleep(date: "2026-12-10", napMinutes: 18).totalMinutes == 18)
        let noSleep = try COROSResponses.sleep("No sleep data found.")
        precondition(noSleep.isEmpty)

        let dateRange = "2026-12-09"..."2026-12-15"
        var plan = Plan()
        let workout = COROSWorkout(id: "run", date: "2026-12-10", name: "Easy run")
        plan.corosTraining.merge(schedule: [workout], covering: dateRange, activities: [], sleep: nights)
        var editedSleep = nights[0]
        editedSleep.score = 84
        plan.corosTraining.merge(schedule: nil, covering: dateRange, activities: nil, sleep: [editedSleep])
        plan.corosTraining.sleepHistoryStart = "2026-11-01"
        plan.corosTraining.sleepSyncThrough = "2026-12-10"
        let copy = try JSONDecoder().decode(Plan.self, from: JSONEncoder().encode(plan))
        precondition(copy.isValid && copy.corosTraining.scheduled.map(\.id) == ["run"])
        precondition(copy.corosTraining.sleep.map(\.date) == ["2026-12-10", "2026-12-09"])
        precondition(copy.corosTraining.sleep.last?.score == 84)
        precondition(copy.corosTraining.sleep.first?.napWindows == nights[1].napWindows)
        precondition(copy.corosTraining.sleepHistoryStart == "2026-11-01")
        precondition(copy.corosTraining.sleepSyncThrough == "2026-12-10")
        let legacy = try JSONDecoder().decode(COROSTraining.self, from: Data(#"{"scheduled":[],"completed":[]}"#.utf8))
        precondition(legacy.isValid && legacy.sleep.isEmpty)
        precondition(legacy.activityHistoryStart == nil && legacy.activitySyncThrough == nil)
        precondition(legacy.sleepHistoryStart == nil && legacy.sleepSyncThrough == nil)

        let today = Plan.date(forKey: "2026-11-30")!
        let historicalDate = Plan.date(forKey: "2026-11-27")!
        var training = COROSTraining()
        training.sleep = [
            COROSSleep(date: "2026-11-30", score: 90),
            COROSSleep(date: "2026-11-27", score: 80),
            COROSSleep(date: "2026-11-26", score: 70)
        ]
        precondition(training.sleepForTodayPage(on: today, today: today)?.date == "2026-11-30")
        precondition(training.sleepForTodayPage(on: historicalDate, today: today)?.date == "2026-11-26")
        training.sleep.removeLast()
        precondition(training.sleepForTodayPage(on: historicalDate, today: today) == nil)

        precondition(COROSTraining.previousSleepRange(before: "2026-11-01") == "2026-08-03"..."2026-10-31")
        precondition(COROSTraining.previousSleepRange(before: "2018-02-01") == "2018-01-01"..."2018-01-31")
        precondition(COROSTraining.previousSleepRange(before: "2018-01-01") == nil)
    }

    private static func testWorkoutCheckInsAndHistory(today: Date) throws {
        let calendar = Calendar(identifier: .gregorian)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        let older = calendar.date(byAdding: .day, value: -12, to: today)!
        let key = Plan.key(today)
        let yesterdayKey = Plan.key(yesterday)

        var plan = Plan()
        plan.hydration.dailyGoal = 300
        plan.workouts[Plan.weekday(today)] = "健身"
        plan.workouts[Plan.weekday(tomorrow)] = "跑步"
        plan.corosTraining.scheduled = [
            COROSWorkout(id: "coros-plan", date: yesterdayKey, name: "輕鬆跑"),
            COROSWorkout(id: "tempo", date: key, name: "節奏跑", scheduleSport: .cycling),
            COROSWorkout(id: "stretch", date: key, name: "伸展", scheduleSport: .strength)
        ]
        plan.corosTraining.completed = [COROSWorkout(id: "activity", date: key, name: "室外跑步")]
        plan.corosTraining.sleep = [
            COROSSleep(date: key, score: 80, mainMinutes: 420),
            COROSSleep(date: yesterdayKey, score: 90)
        ]

        plan.setWorkoutCompleted(true, on: today, now: today)
        plan.setWorkoutCompleted(true, on: today, now: today.addingTimeInterval(60))
        precondition(plan.workoutCheckIns[key]?.title == "節奏跑、伸展")
        precondition(plan.workoutArrangement(on: tomorrow).title == "跑步")
        precondition(plan.workoutArrangement(on: today, useRecordedLocal: false).sports == [.cycling, .strength])
        precondition(Plan.weekDates(containing: yesterday).map(Plan.key).last == yesterdayKey)
        let week = Plan.weekDates(containing: tomorrow)
        precondition(week.count == 7 && week.map(Plan.key).first == key && week.map(Plan.weekday).last == 6)
        precondition(plan.workoutCheckIns[key]?.completedAt == today)
        plan.setWorkoutCompleted(true, on: yesterday, now: today)
        precondition(plan.workoutCheckIns[yesterdayKey]?.title == "輕鬆跑")
        plan.setWorkoutCompleted(true, on: tomorrow, now: today)
        precondition(plan.workoutCheckIns[Plan.key(tomorrow)] == nil)

        let cup = plan.hydration.presets[0]
        let soy = plan.hydration.presets[1]
        precondition(plan.hydration.log(presetID: cup.id, on: yesterday))
        precondition(plan.hydration.log(presetID: soy.id, on: today))
        precondition(plan.hydration.log(presetID: cup.id, on: older))
        let supplement = Supplement(name: "維生素 C")
        let skipped = Supplement(name: "魚油")
        let pending = Supplement(name: "B 群")
        plan.supplements = [supplement, skipped, pending]
        plan.mark(today, id: supplement.id, state: "taken")
        plan.mark(today, id: skipped.id, state: "skipped")
        let pendingOnly = calendar.date(byAdding: .day, value: -2, to: today)!
        plan.mark(pendingOnly, id: pending.id, state: "pending")
        plan.bodyMeasurements = [BodyMeasurement(date: today, weightKG: 64)]

        let restored = try JSONDecoder().decode(Plan.self, from: JSONEncoder().encode(plan))
        precondition(restored.isValid && restored.workoutCheckIns == plan.workoutCheckIns)
        let history = WellnessHistory(plan: restored)
        let days = history.recentDays(count: 7, endingOn: today)
        let summary = WellnessSummary(days: days, waterGoal: restored.hydration.dailyGoal)
        precondition(days.count == 7 && days.last?.date == key)
        precondition(summary.waterMinimum == 250 && summary.waterMaximum == 300 && summary.waterAverage == 275 && summary.goalDays == 1)
        precondition(summary.sleepAverage == 420 && summary.sleepDays == 1 && summary.sleepScoreAverage == 85)
        precondition(days.filter { $0.workout != nil }.count == 2 && days.flatMap(\.activities).count == 1)
        precondition(days.last?.medicationCheckIns.map(\.id) == [supplement.id, skipped.id])
        precondition(days.last?.medication?.entries.count == 3)
        precondition(!history.recordedDays.contains { $0.date == Plan.key(pendingOnly) })
        precondition(restored.bodyMeasurements.first?.weightKG == 64)
        precondition(history.recordedDays.contains { $0.date == Plan.key(older) })
        let month = WellnessSummary(days: history.recentDays(count: 30, endingOn: today), waterGoal: 300)
        precondition(month.waterMinimum == 250 && month.waterMaximum == 300 && month.waterAverage == 267)
        var multipleDrinks = restored
        precondition(multipleDrinks.hydration.log(presetID: cup.id, on: today))
        let dailyTotals = WellnessSummary(days: WellnessHistory(plan: multipleDrinks).recentDays(count: 7, endingOn: today), waterGoal: 300)
        precondition(dailyTotals.waterMinimum == 250 && dailyTotals.waterMaximum == 550 && dailyTotals.waterAverage == 400)
        let empty = WellnessSummary(days: [], waterGoal: 300)
        precondition(empty.waterMinimum == nil && empty.waterMaximum == nil && empty.waterAverage == nil)
        precondition(Plan.displayDate(today) == "2026/11/30")

        plan.setWorkoutCompleted(false, on: today, now: today)
        precondition(plan.workoutCheckIns[key] == nil && plan.workoutCheckIns[yesterdayKey] != nil)
        precondition(plan.record(today).entries.first?.state == "taken")
    }

    private static func testHealthReports() throws {
        var plan = Plan()
        let custom = HealthReportItem(id: "custom-1", category: "自訂分類", name: "新項目", unit: "分")
        plan.healthReports.saveItem(custom, reference: .range("1", "2"))
        plan.healthReports.setResult(" 1.08 ", itemID: custom.id, on: 2024)
        plan.healthReports.setResult("1.10", itemID: custom.id, on: 2026)
        plan.healthReports.setResult(">60", itemID: "egfr", on: 2026)
        plan.healthReports.setResult("無明顯異常", itemID: "chest-xray", on: 2026)
        let data = try JSONEncoder().encode(plan)
        var copy = try JSONDecoder().decode(Plan.self, from: data).healthReports
        precondition(copy.isValid && copy.categories.last == custom.category && copy.contains(name: "新項目", in: "自訂分類"))
        precondition(copy.reference(for: custom)?.isOutside("2.1", unit: custom.unit) == true)
        copy.saveCategory("新分類名稱", replacing: custom.category)
        copy.setCategoryOrder(["新分類名稱"] + copy.categories.filter { $0 != "新分類名稱" })
        precondition(copy.categories.first == "新分類名稱" && !copy.categories.contains(custom.category))
        copy.removeCategory("新分類名稱", movingTo: nil)
        precondition(copy.categories.contains("新分類名稱"))
        let destination = HealthReports.standardCategories[0]
        copy.removeCategory("新分類名稱", movingTo: destination)
        precondition(!copy.categories.contains("新分類名稱") && copy.customItems.first?.category == destination)
        precondition(copy.results[2024]?[custom.id] == "1.08")
        precondition(copy.results[2026]?["egfr"] == ">60" && copy.results[2026]?["chest-xray"] == "無明顯異常")
        precondition(HealthReports.difference(copy.results[2026]?[custom.id], comparedTo: copy.results[2024]?[custom.id]) == "+0.02")
        precondition(HealthReports.difference("1.020", comparedTo: "1.021") == "-0.001")
        precondition(HealthReports.difference(">60", comparedTo: "50") == nil)
        precondition(HealthReports.difference("50", comparedTo: "50 歲") == nil)
        precondition(HealthReports.difference("陰性", comparedTo: nil) == nil)
        let items = Dictionary(uniqueKeysWithValues: copy.items.map { ($0.id, $0) })
        func outside(_ itemID: String, _ value: String?) -> Bool {
            let item = items[itemID]!
            return item.reference?.isOutside(value, unit: item.unit) == true
        }
        precondition(items["d-bil"]?.reference?.label(unit: "mg/dL") == "0.0–0.4 mg/dL")
        precondition(!outside("d-bil", "0.4") && outside("d-bil", "0.41 mg/dL"))
        precondition(!outside("t-bil", "1.2") && outside("t-bil", "0.19"))
        precondition(!outside("hba1c", "５.６％") && outside("hba1c", "5.7%"))
        precondition(outside("tg", "150") && !outside("tg", "<150"))
        precondition(!outside("afp", "7.0") && outside("afp", ">7.0"))
        precondition(outside("egfr", "≤60") && !outside("egfr", ">60") && !outside("egfr", ">=60"))
        precondition(!outside("ca19-9", "<2.00") && outside("ca19-9", "≥27.0"))
        precondition(!outside("cea", "5.5") && outside("cea", "6.6"))
        precondition(outside("urine-protein", "2＋") && !outside("urine-protein", "陰性"))
        precondition(outside("urine-color", "Red") && !outside("urine-color", "淡黃色"))
        precondition(outside("pc-ratio", "150") && !outside("pc-ratio", "Normal"))
        precondition(!outside("t-bil", "未檢查") && !outside("t-bil", nil) && items[custom.id]?.reference == nil)
        let standard = items["t-bil"]!
        copy.saveItem(standard, reference: .atLeast("0.8"))
        precondition(copy.reference(for: standard)?.isOutside("0.2", unit: standard.unit) == true)
        copy.saveItem(standard, reference: nil)
        precondition(copy.reference(for: standard)?.isOutside("0.2", unit: standard.unit) == false)
        copy.setResult(" ", itemID: custom.id, on: 2024)
        precondition(copy.results[2024] == nil && copy.results[2026]?[custom.id] == "1.10")
        copy.removeItem(custom.id)
        precondition(copy.isValid && copy.results[2026]?[custom.id] == nil && copy.reference(for: custom) == nil)
        copy.setResult("3", itemID: "unknown-id", on: 2024)
        precondition(!copy.isValid)
    }

    private static func testInBodyReports() throws {
        var plan = Plan()
        let first = "2026-11-15"
        let second = "2026-11-30"
        let custom = HealthReportItem(id: "inbody-custom-1", category: "我的量測", name: "腿圍", unit: "cm")
        plan.inBodyReports.saveItem(custom, reference: .atLeast("40"))
        plan.inBodyReports.setCategoryOrder([custom.category])
        plan.inBodyReports.setResult("28.4", itemID: "inbody-skeletal-muscle", on: first)
        plan.inBodyReports.setResult("29.1", itemID: "inbody-skeletal-muscle", on: second)
        plan.inBodyReports.setResult(" 42 ", itemID: custom.id, on: second)
        plan.healthReports.setResult("61", itemID: "weight", on: 2026)

        // The annual JSON still uses the same year-keyed object for existing exports.
        let data = try JSONEncoder().encode(plan)
        var raw = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        let annual = raw["healthReports"] as? [String: Any]
        precondition((annual?["results"] as? [String: [String: String]])?["2026"]?["weight"] == "61")
        let copy = try JSONDecoder().decode(Plan.self, from: data)
        precondition(copy.isValid && copy.healthReports.results[2026]?["weight"] == "61")
        raw.removeValue(forKey: "inBodyReports")
        let older = try JSONDecoder().decode(Plan.self, from: JSONSerialization.data(withJSONObject: raw))
        precondition(older.isValid && older.healthReports.results == copy.healthReports.results && older.inBodyReports.results.isEmpty)
        var report = copy.inBodyReports
        precondition(report.results.count == 2 && report.results[second]?[custom.id] == "42")
        precondition(report.categories.first == custom.category && report.reference(for: custom)?.label(unit: "cm") == "≥ 40 cm")
        precondition(InBodyReports.difference(report.results[second]?["inbody-skeletal-muscle"],
                                              comparedTo: report.results[first]?["inbody-skeletal-muscle"]) == "+0.7")
        report.setResult("", itemID: "inbody-skeletal-muscle", on: first)
        precondition(report.results[first] == nil && report.results[second]?.count == 2)
        report.setResult("29", itemID: "inbody-skeletal-muscle", on: "2026-02-30")
        precondition(!report.isValid)
    }

    private static func testAutomaticBackups(start: Date) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let backups = PlanBackups(directory: directory)
        let calendar = Calendar(identifier: .gregorian)
        let nextDay = calendar.date(byAdding: .day, value: 1, to: start)!
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        var plan = Plan()
        let initial = try encoder.encode(plan)

        try backups.record(initial, on: start)
        try backups.record(initial, on: nextDay)
        let unchanged = try backups.snapshots()
        precondition(unchanged.map(\.day) == [Plan.key(start)])

        let custom = HealthReportItem(id: "backup-item", category: "健檢", name: "自訂指標", unit: "分")
        plan.healthReports.saveItem(custom, reference: .atMost("8"))
        plan.healthReports.setCategoryOrder([custom.category])
        plan.healthReports.setResult("7", itemID: custom.id, on: 2024)
        plan.healthReports.setResult("0.5", itemID: "d-bil", on: 2024)
        plan.inBodyReports.setResult("30.2", itemID: "inbody-skeletal-muscle", on: Plan.key(start))
        let edited = try encoder.encode(plan)
        try backups.record(edited, on: start)
        let sameDay = try backups.snapshots()
        precondition(sameDay.count == 1)
        let copy = try JSONDecoder().decode(Plan.self, from: backups.contents(of: sameDay[0]))
        precondition(copy.isValid && copy.healthReports.customItems.first?.name == custom.name)
        precondition(copy.inBodyReports.results[Plan.key(start)]?["inbody-skeletal-muscle"] == "30.2")
        precondition(copy.healthReports.categories.first == custom.category)
        precondition(copy.healthReports.reference(for: custom)?.isOutside("9", unit: custom.unit) == true)
        let results = copy.healthReports.results[2024]
        let bilirubin = copy.healthReports.items.first { $0.id == "d-bil" }!
        precondition(results?[custom.id] == "7" && results?[bilirubin.id] == "0.5")
        precondition(bilirubin.reference?.isOutside(results?[bilirubin.id], unit: bilirubin.unit) == true)
        try backups.preserveBeforeReplacement(edited)

        for offset in 1...PlanBackups.dailyLimit {
            let day = calendar.date(byAdding: .day, value: offset, to: start)!
            plan.hydration.dailyGoal += 100
            try backups.record(encoder.encode(plan), on: day)
        }
        let snapshots = try backups.snapshots()
        let days = snapshots.compactMap(\.day)
        precondition(days.count == PlanBackups.dailyLimit && days.last == Plan.key(nextDay))
        let beforeReplacement = snapshots.first { $0.day == nil }!
        let preserved = try backups.contents(of: beforeReplacement)
        precondition(preserved == edited)
    }

    private static func testRunningMileageAndHistoryRanges(today: Date) {
        let mileage = RunningMileage(activities: [
            COROSWorkout(id: "1", date: "2026-11-27", name: "Evening", distanceKM: 6.5, sportType: 100),
            COROSWorkout(id: "2", date: "2026-11-27", name: "Sport(102)", distanceKM: 3.5),
            COROSWorkout(id: "3", date: "2026-11-27", name: "Run title", distanceKM: 30, sportType: 200),
            COROSWorkout(id: "4", date: "2026-11-30", name: "室外跑步", distanceKM: 8),
            COROSWorkout(id: "5", date: "2026-12-01", name: "Treadmill", distanceKM: 5),
            COROSWorkout(id: "6", date: "2026-12-07", name: "Indoor Run", distanceKM: 4)
        ])
        let calendar = RunningMileage.calendar
        let week = calendar.dateInterval(of: .weekOfYear, for: today)!
        let month = calendar.dateInterval(of: .month, for: today)!
        precondition(mileage.byDay["2026-11-27"] == 10)
        precondition(mileage.distance(in: week) == 13 && mileage.distance(in: month) == 18)

        let older = COROSTraining.previousActivityRange(before: "2026-11-01")
        precondition(older == "2025-11-01"..."2026-10-31")
        precondition(COROSTraining.previousActivityRange(before: "2018-01-01") == "2008-01-01"..."2017-12-31")
        precondition(COROSTraining.previousActivityRange(before: "2008-01-01") == "1998-01-01"..."2007-12-31")
        precondition(COROSTraining.previousActivityRange(before: "1978-01-01") == "1970-01-01"..."1977-12-31")
        precondition(COROSTraining.previousActivityRange(before: "1970-01-01") == nil)

        precondition(COROSTraining.recentSyncRange(through: today, syncedThrough: nil) == "2026-11-01"..."2026-11-30")
        precondition(COROSTraining.recentSyncRange(through: today, syncedThrough: "2026-11-29") == "2026-11-24"..."2026-11-30")
        precondition(COROSTraining.recentSyncRange(through: today, syncedThrough: "2026-11-15") == "2026-11-15"..."2026-11-30")

        let split = COROSTraining.splitDateRange("2024-02-28"..."2024-03-01")
        precondition(split?.older == "2024-02-28"..."2024-02-29")
        precondition(split?.newer == "2024-03-01"..."2024-03-01")
        precondition(COROSTraining.splitDateRange("2024-02-29"..."2024-02-29") == nil)
    }
}
