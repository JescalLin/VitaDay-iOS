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
        testDirectWater(start: monday)
        try testCustomCategoryRemoval(today: monday)
        testReminders()
        testWidgetMedication(monday: monday)
        try testWellnessBackupsAndCOROS()
        try testCOROSSleepSync()
        try testWorkoutCheckInsAndHistory(today: monday)
        var check = Plan.template
        let previous = Date().addingTimeInterval(-86400 * 10)
        let run = COROSWorkout(id:"test-run", date:Plan.key(previous), name:"跑步", distanceKM:3, sportType:100)
        check.corosTraining.scheduled = [run]
        check.corosTraining.completed = [COROSWorkout(id:"test-ride",date:Plan.key(previous),name:"自行車",distanceKM:5,sportType:200)]
        precondition(!check.didCompleteWorkout(on:previous))
        check.corosTraining.completed.append(run)
        precondition(check.didCompleteWorkout(on:previous) && check.workoutCheckIns.isEmpty)
        try testHealthReports()
        try testInBodyReports()
        try testOperation66()
        try testVoyage()
        try testRaceCountdown()
        try testTrainingWidgets()
        try testCOROSHealth()
        try testInterfaceReview()
        try testRepository()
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

    private static func testDirectWater(start: Date) {
        var water = Hydration()
        let cup = water.presets[0].id
        precondition(water.log(presetID: cup, on: start.addingTimeInterval(-1)))
        precondition(water.log(presetID: cup, on: start))
        precondition(water.log(presetID: cup, on: start))
        let first = water.directWaterBatch(since: start, exported: [])
        precondition(first.count == 2 && first[0].id != first[1].id)
        let day = Plan.key(start)
        precondition(water.confirmHealthWater(id: HealthWaterRecord(day: day, entry: first[0]).id))
        let remaining = water.directWaterBatch(since: start, exported: [])
        precondition(remaining.count == 1 && remaining[0].id == first[1].id)
        let sent: Set<String> = [first[1].id.uuidString]
        precondition(water.directWaterBatch(since: start, exported: sent).isEmpty)
        for _ in 0..<201 { precondition(water.log(presetID: cup, on: start)) }
        let batch = water.directWaterBatch(since: start, exported: sent)
        precondition(batch.count == 200)
        let marked = sent.union(batch.map { $0.id.uuidString })
        precondition(water.directWaterBatch(since: start, exported: marked).count == 1)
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
        precondition(training.sleepForTodayPage(on: today)?.date == "2026-11-30")
        precondition(training.sleepForTodayPage(on: historicalDate)?.date == "2026-11-27")
        training.sleep.removeAll { $0.date == "2026-11-27" }
        precondition(training.sleepForTodayPage(on: historicalDate) == nil)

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

extension ModelTests {
    static func testOperation66() throws {
        let start = Plan.date(forKey: "2026-03-01")!
        var round = Operation66(start: start, tasks: ["  閱讀 ", "寫作"])
        let end = Plan.date(forKey: "2026-05-05")!
        precondition(round.isValid && round.tasks.first == "閱讀")
        precondition(round.day(on: start) == 1 && round.day(on: end) == 66)
        precondition(round.date(for: 66) == end)
        precondition(!Operation66(start: start, tasks: ["A", " A "]).isValid)
        precondition(!Operation66(start: start, tasks: [" "]).isValid)
        round.toggle(0, day: 0, now: start)
        round.toggle(0, day: 2, now: start)
        round.toggle(2, day: 1, now: start)
        round.toggle(0, day: 67, now: round.date(for: 67)!)
        precondition(round.checks.isEmpty)
        round.toggle(0, day: 1, now: start)
        precondition(!round.complete(1))
        round.toggle(0, day: 1, now: start)
        precondition(round.checks.isEmpty)
        for day in 1...66 where day != 3 {
            for index in round.tasks.indices { round.toggle(index, day: day, now: end) }
        }
        precondition(round.stats(through: 3).streak == 2)
        precondition(round.stats(through: 4).streak == 1)
        precondition(round.stats(through: 66) == (65, 63, 63))
        for index in round.tasks.indices { round.toggle(index, day: 3, now: end) }
        precondition(round.stats(through: 67) == (66, 66, 66))
        var plan = Plan.template
        plan.challenges = [round, Operation66(start: end, tasks: Operation66.defaults)]
        let data = try JSONEncoder().encode(plan)
        let copy = try JSONDecoder().decode(Plan.self, from: data)
        precondition(copy.isValid && copy.challenges.first?.checks == round.checks)
        precondition(copy.challenges.last?.checks.isEmpty == true)
        var old = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        old.removeValue(forKey: "challenges")
        let legacy = try JSONDecoder().decode(Plan.self, from: JSONSerialization.data(withJSONObject: old))
        precondition(legacy.isValid && legacy.challenges.isEmpty)
    }
}

extension ModelTests {
    static func testRaceCountdown() throws {
        var plan = Plan()
        let legacy = try JSONEncoder().encode(plan)
        var json = try JSONSerialization.jsonObject(with: legacy) as! [String: Any]
        json.removeValue(forKey: "races")
        plan = try JSONDecoder().decode(Plan.self, from: JSONSerialization.data(withJSONObject: json))
        let today = Plan.date(forKey: "2027-03-07")!
        precondition(plan.nextRace(on: today) == nil)
        var half = RunningRace(name: "國道馬", day: "2027-03-07", distance: .half)
        let full = RunningRace(name: "春季馬", day: "2027-03-15", distance: .marathon)
        plan.saveRace(full)
        plan.saveRace(half)
        precondition(plan.nextRace(on: today) == half && half.countdown(from: today) == "今天開跑")
        precondition(half.countdown(from: today.addingTimeInterval(-1)) == "倒數 1 天")
        precondition(full.daysLeft(from: today) == 8)
        precondition(plan.nextRace(on: Plan.date(forKey: "2027-03-08")!) == full)
        precondition(plan.nextRace(on: Plan.date(forKey: "2027-03-16")!) == nil)
        half.day = "2028-03-01"
        plan.saveRace(half)
        precondition(plan.races.count == 2 && plan.nextRace(on: today) == full)
        precondition(half.daysLeft(from: Plan.date(forKey: "2028-02-28")!) == 2)
        plan.challenges = [Operation66(start: today, tasks: ["閱讀"])]
        let copy = try JSONDecoder().decode(Plan.self, from: JSONEncoder().encode(plan))
        precondition(copy.isValid && copy.races == plan.races && copy.challenges.count == 1)
        plan.races.append(half)
        precondition(!plan.isValid)
        precondition(!RunningRace(name: " ", day: full.day, distance: .five).isValid)
        precondition(!RunningRace(name: "測試", day: "2027-02-29", distance: .ten).isValid)
    }
}

extension ModelTests {
    static func testTrainingWidgets() throws {
        let now = Plan.date(forKey: "2027-03-01")!
        let key = Plan.key(now)
        var p = Plan.template
        let round = Operation66(start: now, tasks: ["閱讀", "跑步"])
        p.challenges = [round]
        p.finishTask(round: UUID(), index: 0, key: key, now: now)
        p.finishTask(round: round.id, index: 0, key: "2027-02-28", now: now)
        precondition(p.challenges[0].checks.isEmpty)
        for _ in 0..<2 { p.finishTask(round: round.id, index: 1, key: key, now: now) }
        precondition(p.challenges[0].checks[1] == [1])
        p.finishTraining(key: key, title: "舊課表", now: now)
        p.finishTraining(key: "2027-02-28", title: "健身", now: now)
        precondition(p.workoutCheckIns.isEmpty)
        for _ in 0..<2 { p.finishTraining(key: key, title: "健身", now: now) }
        precondition(p.workoutCheckIns.count == 1 && p.workoutCheckIns[key]?.title == "健身")
        p.monthlyGoalKM = 20
        p.corosTraining.completed = [
            COROSWorkout(id: "a", date: "2027-02-28", name: "跑步", distanceKM: 9),
            COROSWorkout(id: "b", date: key, name: "跑步", distanceKM: 8.5),
            COROSWorkout(id: "c", date: key, name: "單車", distanceKM: 15)
        ]
        let summary = MileageSummary(plan: p, date: now)
        precondition(summary.week == 8.5 && summary.month == 8.5 && summary.goalText == "還差 11.5 km")
        let nextWeek = Calendar.current.date(byAdding: .day, value: 7, to: now)!
        let progress = MileageSummary(plan: p, date: nextWeek)
        precondition(progress.week == 0 && progress.month == 8.5 && progress.goalText == "還差 11.5 km")
        var legacy = try JSONSerialization.jsonObject(with: JSONEncoder().encode(p)) as! [String:Any]
        legacy.removeValue(forKey: "monthlyGoalKM")
        legacy["weeklyGoalKM"] = 20
        var migrated = try JSONDecoder().decode(Plan.self, from: JSONSerialization.data(withJSONObject: legacy))
        precondition(migrated.monthlyGoalKM == 80)
        migrated.monthlyGoalKM = nil
        let cleared = try JSONDecoder().decode(Plan.self, from: JSONEncoder().encode(migrated))
        precondition(cleared.monthlyGoalKM == nil)
        var race = RunningRace(name: "國道馬", day: "2027-03-07", distance: .half)
        precondition(race.targetPace == nil && race.splits.isEmpty)
        race.goalMinutes = 120
        race.packed = [RunningRace.gear[0]]
        precondition(race.targetPace == "5:41 /km" && race.splits.count == 5)
        precondition(race.splits.first?.time == "0:28:26" && race.splits.last?.time == "2:00:00")
        p.saveRace(race)
        let copy = try JSONDecoder().decode(Plan.self, from: JSONEncoder().encode(p))
        precondition(copy.isValid && copy.races == p.races && copy.monthlyGoalKM == 20)
        race.distance = .other
        precondition(race.targetPace == nil && race.splits.isEmpty)
        race.goalMinutes = 0
        precondition(!race.isValid)
        p.monthlyGoalKM = -1
        precondition(!p.isValid)
        for route in [RitualDestination.challenge, .mileage, .races, .today, .water] {
            precondition(RitualDestination(url: route.url) == route)
        }
    }
}

extension ModelTests {
    static func testCOROSHealth() throws {
        let day = "2026-03-08"
        let now = Plan.date(forKey: day)!
        let hrv = """
        Sleep HRV — 2026-03-07 to 2026-03-08
        HRV Assessment — Last 2 days
        2026-03-08:
          HRV Avg: 52 ms — Normal
          Normal Range: 45 - 65 ms
          Baseline: 55 ms
        2026-03-07:
          No data
        Sleep HRV Time Series — Last 2 days
        2026-03-07:
          timestamp=123, hrv=19 ms
        """
        var health = COROSHealth.parse(hrv, source: .hrv, now: now)!
        precondition(health.days.count == 1 && health.days[day]?["HRV Avg"] == "52 ms")
        precondition(health.days[day]?["Baseline"] == "55 ms" && health.days[day]?["Evaluation"] == "Normal")
        let daily = """
        Daily Health Data — Last 1 days | Resting HR (current): 51 bpm | HRV Baseline: 37 ms
        --- 20260308 ---
        Steps: 12,345 | Calories: 400 kcal | Exercise: 1h 5min
        Heart Rate: Avg 78 bpm | Min 45 bpm | Max 153 bpm
        Average Stress: No data
        Test RHR: 53 bpm
        Sleep HR: Avg 49 bpm | Min 43 bpm | Max 64 bpm
        """
        health.merge(COROSHealth.parse(daily, source: .daily, now: now)!)
        precondition(health.current["HRV Baseline"] == "37 ms" && health.days[day]?["Average Stress"] == nil)
        precondition(health.days[day]?["HR Min"] == "45 bpm" && health.days[day]?["Sleep HR Avg"] == "49 bpm")
        precondition(COROSHealth.number(health.days[day]?["Steps"]) == 12345)
        health.merge(COROSHealth.parse("2026-03-08\nShort-Term Load: 30\nLoad Ratio: 1.2", source: .load, now: now)!)
        health.merge(COROSHealth.parse("2026-03-08: 83 %", source: .history, now: now)!)
        health.merge(COROSHealth.parse("2026-03-08: 60.5", source: .weight, now: now)!)
        health.merge(COROSHealth.parse("Recovery: 87%", source: .recovery, now: now)!)
        health.merge(COROSHealth.parse("Threshold Pace: 5:20 /km", source: .fitness, now: now)!)
        precondition(health.days[day]?["Recovery"] == "83 %" && health.current["Recovery"] == "87%")
        precondition(health.days[day]?["Weight"] == "60.5 kg" && health.current["Threshold Pace"] == "5:20 /km")
        precondition(health.days[day]?["Load Ratio"] == "1.2")
        precondition(COROSHealth.parse("unknown", source: .hrv, now: now) == nil)
        var plan = Plan()
        plan.corosHealth = health
        let data = try JSONEncoder().encode(plan)
        let restored = try JSONDecoder().decode(Plan.self, from: data)
        precondition(restored.isValid && restored.corosHealth.days == health.days)
        var legacy = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        legacy.removeValue(forKey: "corosHealth")
        let old = try JSONDecoder().decode(Plan.self, from: JSONSerialization.data(withJSONObject: legacy))
        precondition(old.isValid && old.corosHealth.days.isEmpty)
        precondition(RitualDestination(url: RitualDestination.health.url) == .health)
    }
}

extension ModelTests {
    static func testInterfaceReview() throws {
        for key in ["2000-02-29","2028-02-29","2027-02-28","2026-04-30","2026-12-31"] {
            precondition(Plan.isDateKey(key))
        }
        for key in ["1900-02-29","2100-02-29","2026-00-10","2026-01-00","2026-04-31","2026-13-01",
                    "2026-02-29","0000-01-01","2026/01/01","2026-1-02","2026-01-02 ","２０２６-01-01"] {
            precondition(!Plan.isDateKey(key))
        }
        var plan = Plan()
        plan.records["oops"] = DailyRecord(date: "oops", workout: "休息", entries: [])
        precondition(!plan.isValid)
        let now = Plan.date(forKey: "2026-11-01")!
        let sample = "HRV Assessment — Last 1 day\r\n2026-11-01:\r\n  HRV Avg: 49 ms — Normal\r\n  Baseline: 44 ms"
        let wrapped = String(decoding: try JSONEncoder().encode(sample), as: UTF8.self)
        let parsed = COROSHealth.parse(wrapped, source: .hrv, now: now)
        precondition(parsed?.days["2026-11-01"]?["HRV Avg"] == "49 ms")
        precondition(COROSHealth.unwrapped(sample) == sample)
        precondition(COROSHealth.parse("Error: Timeout", source: .fitness, now: now) == nil)
        let f = COROSHealth.parse("VO2max: 50\nThreshold Pace: 5:01 /km", source: .fitness, now: now)!
        var metrics = f
        metrics.merge(COROSHealth.parse("Recovery: 81%", source: .recovery, now: now)!)
        metrics.merge(COROSHealth.parse("VO2max: 51", source: .fitness, now: now)!)
        precondition(metrics.current["VO2max"] == "51" && metrics.current["Threshold Pace"] == nil)
        precondition(metrics.current["Recovery"] == "81%")
    }
}

extension ModelTests {
    static func testRepository() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = PlanRepository(directory: root)
        let widget = PlanRepository(directory: root)
        let initial = try app.openForApp()
        let water = initial.hydration.presets[0]
        let today = Plan.date(forKey: "2026-12-25")!
        try app.update { $0.challenges = [Operation66(start: today, tasks: ["閱讀"])] }
        let saved = try widget.load()
        let round = saved.challenges[0].id
        DispatchQueue.concurrentPerform(iterations: 12) { index in
            do {
                try (index % 2 == 0 ? app : widget).update { plan in
                    plan.hydration.log(presetID: water.id, on: today)
                    plan.finishTask(round: round, index: 0, key: Plan.key(today), now: today)
                }
            } catch { preconditionFailure("Concurrent save failed \(error)") }
        }
        let stored = try app.load()
        precondition(stored.hydration.total(on: today) == water.milliliters * 12)
        precondition(stored.challenges[0].complete(1))
        do {
            try app.update { $0.monthlyGoalKM = -1 }
            preconditionFailure("Invalid data was saved")
        } catch PlanRepositoryError.invalidPlan {}
        _ = try app.replace(with: initial)
        let snapshot = try app.backupSnapshots().first { $0.day == nil }!
        let recovered = try PlanRepository.decode(app.backupData(for: snapshot))
        precondition(recovered.hydration.entries(on: today).count == 12)
        let live = try widget.load()
        precondition(live.challenges.isEmpty && live.hydration.entries(on: today).isEmpty)
        try FileManager.default.removeItem(at: root.appendingPathComponent("plan.json"))
        do {
            _ = try app.openForApp()
            preconditionFailure("Missing file should not silently reset existing data")
        } catch PlanRepositoryError.recoveryRequired {}
    }
}

extension ModelTests {
    static func testVoyage() throws {
        let start = Plan.date(forKey: "2026-03-01")!
        for aim in Voyage66.Aim.allCases {
            for block in Voyage66.Block.allCases {
                for pace in Voyage66.Pace.allCases {
                    let preferences = Voyage66(aim: aim, block: block, pace: pace)
                    var r = Operation66(start: start, voyage: preferences)
                    precondition(r.isValid && r.tasks.count == pace.count)
                    let end = r.date(for: 66)!
                    var sets = Set<[String]>()
                    let first = r.mission(1,0)
                    r.exchange(1,0,now:start)
                    precondition((first == r.mission(1,0)) == (pace == .hard))
                    for _ in 0..<10 { r.exchange(1,0,now:start) }
                    precondition(first == r.mission(1,0))
                    for d in 1...66 {
                        let date = r.date(for: d)!
                        let names = r.tasks.indices.map { r.mission(d,$0).title }
                        precondition(Set(names).count == pace.count)
                        sets.insert(names)
                        r.exchange(d,0,now:date)
                        let fixed = r.mission(d,0)
                        for i in r.tasks.indices { r.toggle(i, day:d, now:date) }
                        r.exchange(d,0,now:date)
                        precondition(fixed == r.mission(d,0) && r.complete(d))
                    }
                    precondition(sets.count == 66)
                    r.reflect("測試",day:66,now:end)
                    let xp = r.xp(through:66)
                    let daily = 20 + pace.count * r.taskXP
                    precondition(xp == 66 * daily + 9 * 50 + 6 * 30)
                    r.toggle(0,day:1,now:end)
                    precondition(r.complete(1) == (pace == .hard))
                    if pace != .hard { r.toggle(0,day:1,now:end) }
                    precondition(r.xp(through:66) == xp)
                    let copy = try JSONDecoder().decode(Operation66.self,from: JSONEncoder().encode(r))
                    precondition(copy == r && copy.isValid && copy.reflections?[66] == "測試")
                }
            }
        }
    }
}

