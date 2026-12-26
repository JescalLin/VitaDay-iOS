import Foundation
import CommonCrypto

struct StrideMember: Identifiable, Codable {
    var id: String { name }
    let name: String
    var secret: String
    var enabled = true
}

struct StrideDirectory {
    static let owner = "admin"
    private let db: UserDefaults
    private let peopleKey = "VitaDay.members.v1"
    private let adminKey = "Stride.editor.v1"
    init(_ db: UserDefaults = .standard) { self.db = db }
    var members: [StrideMember] {
        guard let data = db.data(forKey: peopleKey) else { return [] }
        return (try? JSONDecoder().decode([StrideMember].self, from: data)) ?? []
    }
    private func save(_ list: [StrideMember]) -> Bool {
        guard let data = try? JSONEncoder().encode(list) else { return false }
        db.set(data, forKey: peopleKey)
        return true
    }
    var initialPassword: Bool { db.string(forKey: adminKey) == nil }
    static func clean(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
    func login(_ raw: String, _ password: String) -> String? {
        let name = Self.clean(raw)
        let expected: String
        if name == Self.owner { expected = db.string(forKey: adminKey) ?? DeviceEditor.initial }
        else if let member = members.first(where: { $0.enabled && $0.name == name }) { expected = member.secret }
        else { return nil }
        let salt = String(expected.prefix { $0 != ":" })
        guard let value = DeviceEditor.verifier(password, salt: salt), value == expected else { return nil }
        return name
    }
    func add(as actorName: String, name raw: String, password: String) -> Bool {
        let name = Self.clean(raw)
        guard actorName == Self.owner, name != Self.owner, !name.isEmpty, name.count <= 32,
              !name.contains(where: { $0.isWhitespace }), !members.contains(where: { $0.name == name }),
              password.count >= 8, let value = DeviceEditor.verifier(password, salt: UUID().uuidString) else { return false }
        return save(members + [StrideMember(name: name, secret: value)])
    }
    func toggle(as actorName: String, name: String) -> Bool {
        var list = members
        guard actorName == Self.owner, let i = list.firstIndex(where: { $0.name == name }) else { return false }
        list[i].enabled.toggle()
        return save(list)
    }
    func change(name: String, old: String, new: String) -> Bool {
        guard new.count >= 8, old != new, login(name, old) == name,
              let value = DeviceEditor.verifier(new, salt: UUID().uuidString) else { return false }
        if name == Self.owner { db.set(value, forKey: adminKey); return true }
        var list = members
        guard let i = list.firstIndex(where: { $0.name == name }) else { return false }
        list[i].secret = value
        return save(list)
    }
}

private enum DeviceEditor {
    static let initial = "47f068cf20a94f31ae027d9b58e13b093996e5c98cad66c3:VMKXss6W8JvvHPOdsQb0H4oF5XaDtypKBgau4BHjmzA="
    static func verifier(_ value: String, salt: String) -> String? {
        guard !value.isEmpty, value.utf8.count <= 512 else { return nil }
        let bytes = Array(salt.utf8)
        var result = [UInt8](repeating: 0, count: 32)
        let status = value.withCString { pointer in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), pointer, value.utf8.count,
                                 bytes, bytes.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                                 600000, &result, 32)
        }
        guard status == kCCSuccess else { return nil }
        return salt + ":" + Data(result).base64EncodedString()
    }
}

struct StrideLesson: Codable, Identifiable {
    var id = UUID()
    var title = ""
    var series = ""
    var url = ""
    var date = Date()
    var minutes = 15
    var note = ""
    var checkedAt: Date?
    var target: String?
    var marks: [String:Date]?
    func visible(to name: String) -> Bool {
        !name.isEmpty && (name == StrideDirectory.owner || target == nil || target == name)
    }
    func completed(by name: String) -> Date? {
        name == StrideDirectory.owner ? checkedAt : marks?[name]
    }
    mutating func check(_ name: String, now: Date = Date()) {
        guard visible(to: name), target == nil || target == name else { return }
        let current = completed(by: name)
        guard current != nil || Calendar.current.startOfDay(for: date) <= now else { return }
        let updated: Date? = current == nil ? now : nil
        if name == StrideDirectory.owner { checkedAt = updated }
        else {
            var all = marks ?? [:]
            all[name] = updated
            marks = all
        }
    }
    func weekly(_ count: Int) -> [Self] {
        (0..<min(52,max(1,count))).compactMap { index in
            if index == 0 { return self }
            guard let next = Calendar.current.date(byAdding: .day, value: 7 * index, to: date) else { return nil }
            var copy = self
            copy.id = UUID()
            copy.date = next
            copy.checkedAt = nil
            copy.marks = nil
            return copy
        }
    }
}

struct StrideResult: Codable, Identifiable {
    var id = UUID()
    let day: String
    let km: Double
    let seconds: Int
}

// Read lap summaries only, without importing coordinates or duplicating COROS mileage.
final class StrideTCX: NSObject, XMLParserDelegate {
    private var parts: [String] = []
    private var reading = false
    private var text = ""
    private var start: Date?
    private var metres = 0.0
    private var seconds = 0.0
    private var laps = 0
    private var times = 0
    private var distances = 0
    private var activities = 0
    func parse(_ data: Data) -> (Date, Double, Int)? {
        guard data.count <= 25_000_000 else { return nil }
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.shouldProcessNamespaces = true
        parser.delegate = self
        guard parser.parse(), let start, activities == 1, laps > 0, times == laps, distances == laps,
              (1...200000).contains(metres), (1...200000).contains(seconds) else { return nil }
        return (start, metres / 1000, Int(seconds.rounded()))
    }
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String:String] = [:]) {
        parts.append(elementName)
        text = ""
        if elementName == "Activity" {
            activities += 1
            reading = attributeDict["Sport"] == "Running"
        }
        if reading && elementName == "Lap" {
            laps += 1
            if start == nil, let raw = attributeDict["StartTime"] {
                let format = ISO8601DateFormatter()
                start = format.date(from: raw)
                if start == nil {
                    format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                    start = format.date(from: raw)
                }
            }
        }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        _ = parts.popLast()
        if elementName == "Activity" { reading = false }
        guard reading, parts.last == "Lap", let n = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)), n >= 0 else { return }
        if elementName == "DistanceMeters" { distances += 1; metres += n }
        if elementName == "TotalTimeSeconds" { times += 1; seconds += n }
    }
}
