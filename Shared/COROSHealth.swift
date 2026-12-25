import Foundation

struct COROSHealth: Codable {
    typealias Fields = [String: String]
    var days: [String: Fields] = [:]
    var current: Fields = [:]
    var updated: [String: Date] = [:]

    var isValid: Bool {
        days.allSatisfy { Plan.isDateKey($0.key) && Self.valid($0.value) } && Self.valid(current)
    }

    private static func valid(_ fields: Fields) -> Bool {
        fields.allSatisfy { !$0.key.isEmpty && $0.key.count < 100 && !$0.value.isEmpty && $0.value.count <= 250 }
    }

    mutating func merge(_ batch: Self) {
        for (date, fields) in batch.days { days[date, default: [:]].merge(fields) { _, new in new } }
        // Clear obsolete snapshot fields only for sources that actually refreshed.
        for source in [Source.daily, .recovery, .fitness] where batch.updated[source.rawValue] != nil {
            current = current.filter { key, _ in Self.snapshotSource(key) != source }
        }
        current.merge(batch.current) { _, new in new }
        updated.merge(batch.updated) { _, new in new }
    }

    private static func snapshotSource(_ key: String) -> Source {
        if ["Resting HR (current)", "HRV Baseline"].contains(key) { return .daily }
        if ["Recovery", "Level", "Estimated Full Recovery"].contains(key) { return .recovery }
        return .fitness
    }

    static func number(_ value: String?) -> Double? {
        guard let text = value?.replacingOccurrences(of: ",", with: ""),
              let range = text.range(of: #"\d+(?:\.\d+)?"#, options: .regularExpression),
              let number = Double(text[range]), number.isFinite else { return nil }
        return number
    }

    enum Source: String, CaseIterable {
        case hrv = "夜間 HRV", daily = "每日健康", fitness = "跑步能力"
        case recovery = "目前恢復", load = "訓練負荷", history = "恢復紀錄", weight = "體重"
    }

    static func unwrapped(_ text: String) -> String {
        guard text.first(where: { !$0.isWhitespace }) == "\"" else { return text }
        return (try? JSONDecoder().decode(String.self, from: Data(text.utf8))) ?? text
    }

    static func parse(_ text: String, source: Source, now: Date) -> Self? {
        var result = Self()
        var date: String?
        var assessment = false
        let lines = unwrapped(text).components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        func put(_ field: String, _ raw: String, at key: String?) {
            let value = raw.trimmingCharacters(in: .whitespaces)
            guard !value.isEmpty, value.count <= 250, !["No data", "N/A", "-", "--"].contains(value) else { return }
            if let key { result.days[key, default: [:]][field] = value }
            else { result.current[field] = value }
        }
        for line in lines where !line.isEmpty {
            if source == .hrv {
                if line.hasPrefix("Sleep HRV Time Series") { break }
                if line.hasPrefix("HRV Assessment") { assessment = true; continue }
                if !assessment { continue }
            }
            if source == .daily && line.hasPrefix("--- ") {
                let digits = line.filter(\.isNumber)
                date = nil
                if digits.count == 8 {
                    let key = "\(digits.prefix(4))-\(digits.dropFirst(4).prefix(2))-\(digits.suffix(2))"
                    if Plan.isDateKey(key) { date = key }
                }
                continue
            }
            if line.count >= 10, line.dropFirst(4).first == "-", Plan.isDateKey(String(line.prefix(10))) {
                date = String(line.prefix(10))
                let tail = String(line.dropFirst(10)).trimmingCharacters(in: CharacterSet(charactersIn: ": "))
                if source == .history { put("Recovery", tail, at: date) }
                if source == .weight, let kg = Double(tail), kg.isFinite, kg > 0 { put("Weight", "\(kg) kg", at: date) }
                continue
            }
            if source == .daily, let date, line.hasPrefix("Heart Rate:") || line.hasPrefix("Sleep HR:") {
                let prefix = line.hasPrefix("Sleep HR:") ? "Sleep HR" : "HR"
                for part in line.split(separator: "|") {
                    let tokens = part.split(separator: " ")
                    for label in ["Avg", "Min", "Max"] {
                        if let i = tokens.firstIndex(of: Substring(label)), i + 1 < tokens.count,
                           let n = Int(tokens[i + 1]), n > 0 { put("\(prefix) \(label)", "\(n) bpm", at: date) }
                    }
                }
                continue
            }
            for piece in line.components(separatedBy: " | ") {
                guard let colon = piece.firstIndex(of: ":") else { continue }
                let name = piece[..<colon].trimmingCharacters(in: .whitespaces)
                let value = piece[piece.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                switch source {
                case .hrv:
                    guard let date else { continue }
                    if name == "HRV Avg" {
                        let parts = value.components(separatedBy: " — ")
                        if let n = number(parts.first), n > 0, parts[0].contains("ms") {
                            put(name, parts[0], at: date)
                            if parts.count > 1 { put("Evaluation", parts[1], at: date) }
                        }
                    } else if ["Normal Range", "Baseline"].contains(name) { put(name, value, at: date) }
                case .daily:
                    if ["Resting HR (current)", "HRV Baseline"].contains(name) { put(name, value, at: nil) }
                    else if let date, ["Steps","Calories","Exercise","Average Stress","Relaxed","Low","Medium","High",
                                       "Test RHR","Total","Deep","Light","REM","Awake"].contains(name) {
                        put(name, value, at: date)
                    }
                case .load:
                    if let date, ["Comment","Short-Term Load","Long-Term Load","Load Ratio"].contains(name) {
                        put(name, value, at: date)
                    }
                case .fitness, .recovery:
                    let known = ["Recovery","Level","Estimated Full Recovery","Running Level","Threshold Pace",
                                 "Threshold HR","Threshold Heart Rate","VO2max","VO₂max"]
                    if known.contains(name) || (name.count < 100 && name.hasSuffix(" Prediction")) {
                        put(name, value, at: nil)
                    }
                default: break
                }
            }
        }
        guard !result.days.isEmpty || !result.current.isEmpty || lines.first?.hasPrefix("No ") == true ||
              (source == .hrv && assessment && lines.contains("No data")) else { return nil }
        result.updated[source.rawValue] = now
        return result
    }
}
