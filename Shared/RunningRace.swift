import Foundation

struct RunningRace: Codable, Identifiable, Equatable {
    enum Distance: String, Codable, CaseIterable {
        case marathon = "全馬", half = "半馬", ten = "10K", five = "5K", other = "其他"
    }

    var id = UUID()
    var name: String
    var day: String
    var distance: Distance
    var goalMinutes: Int?
    var packed: Set<String>?
    static let gear = ["號碼布與晶片", "跑鞋與襪子", "比賽服裝", "手錶充電", "補給與水", "交通與寄物"]

    var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && Plan.isDateKey(day) &&
        (goalMinutes.map { (1...1439).contains($0) } ?? true)
    }

    func daysLeft(from now: Date) -> Int? {
        guard let raceDate = Plan.date(forKey: day) else { return nil }
        let calendar = Calendar(identifier: .gregorian)
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                       to: calendar.startOfDay(for: raceDate)).day
    }

    func countdown(from now: Date) -> String {
        guard let days = daysLeft(from: now) else { return "日期無效" }
        if days < 0 { return "已結束" }
        return days == 0 ? "今天開跑" : "倒數 \(days) 天"
    }

    static func earlier(_ a: Self, _ b: Self) -> Bool {
        (a.day, a.name, a.id.uuidString) < (b.day, b.name, b.id.uuidString)
    }
}

extension Plan {
    func nextRace(on now: Date) -> RunningRace? {
        let today = Self.key(now)
        return races.lazy.filter { $0.day >= today }.min(by: RunningRace.earlier)
    }

    mutating func saveRace(_ race: RunningRace) {
        guard race.isValid else { return }
        if let index = races.firstIndex(where: { $0.id == race.id }) {
            races[index] = race
        } else {
            races.append(race)
        }
    }
}

extension RunningRace {
    var kilometers: Double? {
        switch distance {
        case .marathon: return 42.195
        case .half: return 21.0975
        case .ten: return 10
        case .five: return 5
        case .other: return nil
        }
    }

    var targetPace: String? {
        guard let goalMinutes, let kilometers else { return nil }
        let seconds = Int((Double(goalMinutes * 60) / kilometers).rounded())
        return String(format: "%d:%02d /km", seconds / 60, seconds % 60)
    }

    var splits: [(label: String, time: String)] {
        guard let goalMinutes, let kilometers else { return [] }
        let markers = Array(stride(from: 5.0, to: kilometers, by: 5.0)) + [kilometers]
        return markers.map { km in
            let seconds = Int((Double(goalMinutes * 60) * km / kilometers).rounded())
            let label = km == kilometers ? "終點" : "\(Int(km)) km"
            return (label, String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60))
        }
    }
}
