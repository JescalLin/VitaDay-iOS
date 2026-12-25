import Foundation

struct Operation66: Codable, Identifiable, Equatable {
    static let duration = 66
    static let defaults = [
        "起床後喝一杯水", "起床後 1 小時不滑手機", "運動 45 分鐘或按課表休息",
        "閱讀 10 頁", "寫下今天的心得", "睡前 1 小時不滑手機"
    ]

    let id: UUID
    let start: String
    let tasks: [String]
    // Task positions are stable throughout each round. Days are numbered 1...66.
    private(set) var checks: [Int: Set<Int>] = [:]

    init(start: Date, tasks: [String]) {
        id = UUID()
        self.start = Plan.key(start)
        self.tasks = tasks.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    var isValid: Bool {
        guard Plan.isDateKey(start), (1...12).contains(tasks.count),
              Set(tasks).count == tasks.count,
              tasks.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.count <= 60 })
        else { return false }
        return checks.allSatisfy { day, values in
            (1...Self.duration).contains(day) && !values.isEmpty && values.isSubset(of: tasks.indices)
        }
    }

    func day(on date: Date) -> Int {
        guard let first = Plan.date(forKey: start) else { return 0 }
        let calendar = Calendar(identifier: .gregorian)
        return (calendar.dateComponents([.day], from: calendar.startOfDay(for: first),
                                         to: calendar.startOfDay(for: date)).day ?? -1) + 1
    }

    func date(for day: Int) -> Date? {
        guard let first = Plan.date(forKey: start) else { return nil }
        return Calendar(identifier: .gregorian).date(byAdding: .day, value: day - 1, to: first)
    }

    mutating func toggle(_ index: Int, day: Int, now: Date = Date()) {
        guard tasks.indices.contains(index), (1...Self.duration).contains(day),
              day <= self.day(on: now) else { return }
        if !checks[day, default: []].insert(index).inserted {
            checks[day]?.remove(index)
            if checks[day]?.isEmpty == true { checks.removeValue(forKey: day) }
        }
    }

    func complete(_ day: Int) -> Bool { checks[day]?.count == tasks.count }

    func stats(through today: Int) -> (total: Int, streak: Int, best: Int) {
        var total = 0, streak = 0, best = 0
        for day in 1...Self.duration where day <= today {
            if complete(day) {
                total += 1
                streak += 1
                best = max(best, streak)
            } else if day < today {
                streak = 0
            }
        }
        return (total, streak, best)
    }
}
