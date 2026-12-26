import Foundation

enum COROSResponseError: LocalizedError {
    case unexpectedFormat

    var errorDescription: String? { "COROS 回傳了無法辨識的資料。" }
}

enum COROSResponses {
    struct ActivityPage {
        let activities: [COROSWorkout]
        let hasMore: Bool
    }

    struct ScheduleEntry {
        var workout: COROSWorkout
        var planID: String?
        var scheduledID: String?
    }

    struct PlanCourseKey: Hashable {
        let date: String
        let name: String
    }

    private struct Course: Decodable {
        let courseName: String
        let sportType: Int
    }

    static func schedule(_ response: String) throws -> [ScheduleEntry] {
        let lines = lines(in: response)
        if lines.first?.hasPrefix("No training schedule found") == true {
            return []
        }
        guard lines.first?.hasPrefix("Training Schedule") == true else {
            throw COROSResponseError.unexpectedFormat
        }

        var date: String?
        var nextWorkoutStartsAfterBlank = false
        var entries: [ScheduleEntry] = []
        for line in lines.dropFirst() {
            if line.utf8.count == 10, Plan.isDateKey(line) {
                date = line
                nextWorkoutStartsAfterBlank = true
                continue
            }
            guard let date else { continue }
            if line.isEmpty {
                nextWorkoutStartsAfterBlank = true
                continue
            }
            if line.hasPrefix("Use Plan ID") || line.hasPrefix("For standalone") { break }
            if line.hasPrefix("Distance:") || line.hasPrefix("Estimated Time:") || line.hasPrefix("Duration:") {
                guard let index = entries.indices.last, entries[index].workout.date == date else {
                    throw COROSResponseError.unexpectedFormat
                }
                updateMetrics(&entries[index].workout, from: line)
                continue
            }

            let metadata = ["Plan ID:", "idInPlan:", "Load:", "Sport Type:", "SportType:", "Sport:",
                            "Workout ID:", "Status:", "Estimated Load:"]
            if metadata.contains(where: { line.hasPrefix($0) }) {
                guard let index = entries.indices.last, entries[index].workout.date == date else { continue }
                if let planID = value("Plan ID:", in: line), let number = UInt64(planID), number > 0 {
                    entries[index].planID = planID
                }
                if let scheduledID = value("idInPlan:", in: line), let number = UInt64(scheduledID), number > 0 {
                    entries[index].scheduledID = scheduledID
                }
                if let sport = value("Sport Type:", in: line) ?? value("SportType:", in: line) ?? value("Sport:", in: line) {
                    entries[index].workout.scheduleSport = Int(sport).flatMap { WorkoutSport(courseCode: $0) } ?? WorkoutSport(name: sport)
                }
                continue
            }
            let names = line.split(separator: ".", maxSplits: 1)
            let numbered = names.count == 2 && Int(names[0]) != nil
            if nextWorkoutStartsAfterBlank || entries.last?.workout.date != date || numbered {
                let name = numbered ? names[1].trimmingCharacters(in: .whitespaces) : line
                let workout = COROSWorkout(id: "schedule-\(date)-\(entries.count)", date: date, name: name)
                entries.append(ScheduleEntry(workout: workout))
                nextWorkoutStartsAfterBlank = false
            }
        }
        guard !entries.isEmpty, entries.allSatisfy({ $0.workout.isValid }) else {
            throw COROSResponseError.unexpectedFormat
        }
        for index in entries.indices {
            let entry = entries[index]
            if let scheduledID = entry.scheduledID {
                entries[index].workout.id = "course-\(entry.workout.date)-\(entry.planID ?? "standalone")-\(scheduledID)"
            }
        }
        guard Set(entries.map(\.workout.id)).count == entries.count else { throw COROSResponseError.unexpectedFormat }
        return entries
    }

    static func planCourseSports(_ response: String) -> [PlanCourseKey: WorkoutSport] {
        var date: String?
        var matches: [PlanCourseKey: Set<WorkoutSport>] = [:]
        for line in lines(in: response) {
            if line.hasPrefix("Day ") {
                let key = String(line.suffix(10))
                date = Plan.isDateKey(key) ? key : nil
            }
            if let date, let course = course(in: line), let sport = WorkoutSport(courseCode: course.sportType) {
                matches[PlanCourseKey(date: date, name: course.courseName), default: []].insert(sport)
            }
        }
        return matches.compactMapValues { $0.count == 1 ? $0.first : nil }
    }

    static func scheduledCourseSport(_ response: String) -> WorkoutSport? {
        lines(in: response).lazy.compactMap { course(in: $0) }.first.flatMap { WorkoutSport(courseCode: $0.sportType) }
    }

    private static func course(in line: String) -> Course? {
        guard let payload = ["Course JSON:", "Workout JSON:"].first(where: { line.hasPrefix($0) }) else { return nil }
        return try? JSONDecoder().decode(Course.self, from: Data(line.dropFirst(payload.count).utf8))
    }

    static func activityPage(_ response: String) throws -> ActivityPage {
        let lines = lines(in: response)
        if lines.first?.contains("(0 records)") == true ||
            lines.first?.hasPrefix("No sport records found") == true {
            return ActivityPage(activities: [], hasMore: false)
        }
        guard let header = lines.first, header.hasPrefix("Sport Records") else {
            throw COROSResponseError.unexpectedFormat
        }

        var workouts: [COROSWorkout] = []
        for line in lines.dropFirst() {
            if let divider = line.range(of: " — "),
               let period = line[..<divider.lowerBound].firstIndex(of: "."),
               Int(line[..<period]) != nil {
                let date = String(line[divider.upperBound...])
                let title = line[line.index(after: period)..<divider.lowerBound].trimmingCharacters(in: .whitespaces)
                workouts.append(COROSWorkout(id: "", date: date, name: title))
            } else if let index = workouts.indices.last {
                updateMetrics(&workouts[index], from: line)
                if let raw = value("Training Load:", in: line) ?? value("Load:", in: line) ?? value("TL:", in: line),
                   let n = Int(raw.prefix(while: { $0.isNumber })) {
                    workouts[index].trainingLoad = n
                }
                if let id = value("LabelId:", in: line), !id.isEmpty {
                    workouts[index].id = "activity-\(id)"
                }
                if let type = value("SportType:", in: line).flatMap(Int.init) {
                    workouts[index].sportType = type
                }
            }
        }
        guard !workouts.isEmpty, workouts.allSatisfy(\.isValid) else {
            throw COROSResponseError.unexpectedFormat
        }
        let reportedCount = header.range(of: #"(?<=\()\d+(?= records?\))"#, options: .regularExpression)
            .flatMap { Int(header[$0]) }
        return ActivityPage(activities: workouts, hasMore: (reportedCount ?? workouts.count) > workouts.count)
    }

    static func sleep(_ response: String) throws -> [COROSSleep] {
        let output = lines(in: response)
        if output.first?.hasPrefix("No sleep") == true { return [] }
        guard output.first?.hasPrefix("Sleep Overview") == true else {
            throw COROSResponseError.unexpectedFormat
        }
        var nights: [COROSSleep] = []
        for line in output.dropFirst() {
            if line.utf8.count == 10, Plan.isDateKey(line) {
                nights.append(COROSSleep(date: line))
                continue
            }
            guard let index = nights.indices.last, let separator = line.firstIndex(of: ":") else { continue }
            let field = line[..<separator]
            let value = line[line.index(after: separator)...].trimmingCharacters(in: .whitespaces)
            switch field {
            case "Sleep Score": nights[index].score = Int(value).flatMap { (1...100).contains($0) ? $0 : nil }
            case "Daily Sleep": nights[index].dailyMinutes = sleepMinutes(value)
            case "Main Sleep (asleep)": nights[index].mainMinutes = sleepMinutes(value)
            case "Main Sleep Period (incl. awake)": nights[index].mainPeriodMinutes = sleepMinutes(value)
            case "Naps Total", "Naps Total (asleep)": nights[index].napMinutes = sleepMinutes(value)
            case "Awake Time": nights[index].awakeMinutes = sleepMinutes(value)
            case "Awake Count":
                nights[index].awakeCount = value.split(separator: " ").first
                    .flatMap { boundedNumber(String($0), max: 1_500) }
            case "Deep Sleep Ratio": nights[index].deepPercent = percent(value)
            case "Light Sleep Ratio": nights[index].lightPercent = percent(value)
            case "REM Ratio": nights[index].remPercent = percent(value)
            case "Awake Ratio": nights[index].awakePercent = percent(value)
            case "Main Sleep Window": nights[index].mainWindow = sleepWindow(value)
            case "Nap Window":
                if let window = sleepWindow(value), nights[index].napWindows?.contains(window) != true {
                    nights[index].napWindows = (nights[index].napWindows ?? []) + [window]
                }
            default: continue
            }
        }
        guard !nights.isEmpty else { throw COROSResponseError.unexpectedFormat }
        return nights.filter(\.hasData)
    }

    private static func sleepWindow(_ value: String) -> String? {
        let pattern = #"^\d{4}-\d{2}-\d{2} \d{2}:\d{2} - \d{4}-\d{2}-\d{2} \d{2}:\d{2}$"#
        return value.range(of: pattern, options: .regularExpression) != nil ? value : nil
    }

    private static func sleepMinutes(_ value: String) -> Int? {
        let duration = value.prefix { $0 != "(" }.trimmingCharacters(in: .whitespaces)
        let parts = duration.split(separator: "h", maxSplits: 1, omittingEmptySubsequences: false)
        var hours = 0
        if parts.count == 2 {
            guard let parsed = boundedNumber(parts[0].trimmingCharacters(in: .whitespaces), max: 25) else { return nil }
            hours = parsed
        }
        guard let tail = parts.last?.trimmingCharacters(in: .whitespaces) else { return nil }
        if tail.isEmpty, parts.count == 2 { return hours * 60 }
        guard tail.hasSuffix("min"),
              let minutes = boundedNumber(tail.dropLast(3).trimmingCharacters(in: .whitespaces),
                                          max: parts.count == 2 ? 59 : 1_500),
              hours * 60 + minutes <= 1_500 else { return nil }
        return hours * 60 + minutes
    }

    private static func percent(_ value: String) -> Int? {
        guard value.hasSuffix("%") else { return nil }
        return boundedNumber(value.dropLast().trimmingCharacters(in: .whitespaces), max: 100)
    }

    private static func boundedNumber(_ value: String, max: Int) -> Int? {
        guard let number = Int(value), (0...max).contains(number) else { return nil }
        return number
    }

    private static func lines(in response: String) -> [String] {
        return COROSHealth.unwrapped(response).trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    private static func updateMetrics(_ workout: inout COROSWorkout, from line: String) {
        if let distance = value("Distance:", in: line), distance.hasSuffix(" km"),
           let kilometers = Double(distance.dropLast(3)), kilometers.isFinite, kilometers >= 0 {
            workout.distanceKM = kilometers
        }
        if let duration = value("Estimated Time:", in: line) ?? value("Duration:", in: line) {
            let parts = duration.split(separator: ":", omittingEmptySubsequences: false)
            let numbers = parts.compactMap { Int($0) }
            if (2...3).contains(parts.count), parts.count == numbers.count,
               numbers.allSatisfy({ (0...9_999).contains($0) }), numbers.dropFirst().allSatisfy({ $0 < 60 }) {
                let seconds = numbers.reduce(0) { $0 * 60 + $1 }
                if seconds > 0 { workout.durationSeconds = seconds }
            }
        }
    }

    private static func value(_ label: String, in line: String) -> String? {
        line.components(separatedBy: "|").lazy.map { $0.trimmingCharacters(in: .whitespaces) }
            .first(where: { $0.hasPrefix(label) })
            .map { $0.dropFirst(label.count).trimmingCharacters(in: .whitespaces) }
    }
}
