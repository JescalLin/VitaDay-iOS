import Foundation

struct HealthReportItem: Codable, Identifiable {
    let id: String
    var category: String
    let name: String
    let unit: String

    var reference: HealthReportReference? { Self.references[id] }

    // Reference values printed on the 2024 report. Item IDs also identify saved results.
    private static let references: [String: HealthReportReference] = [
        "bmi": .range("18.5", "23.99"), "waist": .range("0", "89.9"),
        "sbp": .range("90", "140"), "dbp": .range("60", "90"), "pulse": .range("60", "100"),
        "vision-r": .range("0.8", "2.0"), "vision-l": .range("0.8", "2.0"),
        "iop-r": .range("0", "21"), "iop-l": .range("0", "21"),
        "wbc": .range("3.80", "10.40"), "rbc": .range("4.10", "5.90"), "hb": .range("13.0", "17.0"),
        "hct": .range("39.0", "52.0"), "mcv": .range("82.0", "101.0"), "mch": .range("27.0", "33.0"),
        "mchc": .range("31.0", "36.0"), "platelets": .range("140", "400"),
        "alt": .lessThan("41"), "ast": .range("13", "39"), "alp": .range("34", "104"),
        "ggt": .range("9", "64"), "protein": .range("6.4", "8.9"), "albumin": .range("3.5", "5.7"),
        "globulin": .range("2.1", "3.5"), "ag": .greaterThan("1"),
        "d-bil": .range("0.0", "0.4"), "t-bil": .range("0.2", "1.2"), "amylase": .range("29", "103"),
        "bun": .range("7", "25"), "cr": .range("0.70", "1.30"), "egfr": .greaterThan("60"), "ua": .range("4.4", "7.6"),
        "glucose-ac": .range("70", "100"), "hba1c": .range("4.0", "5.6"), "insulin": .range("2.6", "24.9"),
        "homa-ir": .lessThan("3.00"),
        "tg": .lessThan("150"), "tc": .range("0", "200"), "hdl": .greaterThan("40"), "ldl": .range("0", "130"),
        "tc-hdl": .lessThan("5.0"), "ldh": .range("140", "271"), "cpk": .range("30", "223"),
        "afp": .atMost("7.0"), "cea": .cea, "ca72-4": .lessThan("6.9"), "ca19-9": .lessThan("27.0"),
        "urine-ph": .range("5.0", "9.0"), "urine-glucose": .negative, "urine-protein": .negative,
        "urine-blood": .negative, "urine-sg": .range("1.005", "1.030"), "urine-ketones": .negative,
        "urobilinogen": .range("0.1", "1.0"), "urine-bilirubin": .negative, "nitrite": .negative,
        "urine-leukocytes": .negative, "urine-color": .urineColor, "pc-ratio": .proteinCreatinine
    ]

    // Stable identifiers keep annual results attached when a display label changes.
    static let standard: [Self] = {
        func group(_ category: String, _ rows: [(String, String, String)]) -> [Self] {
            rows.map { Self(id: $0.0, category: category, name: $0.1, unit: $0.2) }
        }
        return [
            group("身體理學檢查", [
                ("height", "身高", "cm"), ("weight", "體重", "kg"),
                ("bmi", "身體質量指數 BMI", "kg/m²"), ("waist", "腰圍", "cm"),
                ("sbp", "收縮壓", "mmHg"), ("dbp", "舒張壓", "mmHg"), ("pulse", "脈搏", "次/分"),
                ("vision-r", "矯正視力（右眼）", ""), ("vision-l", "矯正視力（左眼）", ""),
                ("color-vision", "辨色力", ""), ("hearing-r", "右耳聽力", ""), ("hearing-l", "左耳聽力", "")
            ]),
            group("眼壓檢查", [("iop-r", "右眼眼壓", "mmHg"), ("iop-l", "左眼眼壓", "mmHg")]),
            group("血液常規檢驗", [
                ("wbc", "白血球 WBC", "10³/μL"), ("rbc", "紅血球 RBC", "10⁶/μL"),
                ("hb", "血色素 Hb", "g/dL"), ("hct", "血球容積比 Hct", "%"),
                ("mcv", "平均血球體積 MCV", "fL"), ("mch", "平均紅血球血紅素 MCH", "pg"),
                ("mchc", "紅血球平均血色素濃度 MCHC", "g/dL"), ("platelets", "血小板", "10³/μL")
            ]),
            group("肝功能檢驗", [
                ("alt", "肝功能 SGPT（ALT）", "U/L"), ("ast", "肝功能 SGOT（AST）", "U/L"),
                ("alp", "鹼性磷酸酶 ALP", "U/L"), ("ggt", "麩胺基酸轉移酶 γ-GT", "U/L"),
                ("protein", "總蛋白", "g/dL"), ("albumin", "白蛋白", "g/dL"),
                ("globulin", "球蛋白", "g/dL"), ("ag", "白蛋白／球蛋白比 A/G", "")
            ]),
            group("膽功能檢驗", [("d-bil", "直接膽紅素 D-Bil", "mg/dL"), ("t-bil", "總膽紅素 T-Bil", "mg/dL")]),
            group("胰臟炎檢驗", [("amylase", "澱粉酶 Amylase", "U/L")]),
            group("腎功能檢驗", [
                ("bun", "尿素氮 BUN", "mg/dL"), ("cr", "肌酸酐 Cr", "mg/dL"),
                ("egfr", "腎絲球過濾率 eGFR", "mL/min/1.73 m²")
            ]),
            group("尿酸檢驗", [("ua", "尿酸 UA", "mg/dL")]),
            group("血糖檢驗", [("glucose-ac", "飯前血糖", "mg/dL"), ("hba1c", "醣化血色素 HbA1c", "%")]),
            group("胰島素檢驗", [("insulin", "胰島素", "μU/mL"), ("homa-ir", "胰島素阻抗 HOMA-IR", "")]),
            group("血脂肪檢驗", [
                ("tg", "三酸甘油脂 TG", "mg/dL"), ("tc", "總膽固醇", "mg/dL"),
                ("hdl", "高密度脂蛋白膽固醇 HDL-C", "mg/dL"), ("ldl", "低密度脂蛋白膽固醇 LDL-C", "mg/dL"),
                ("tc-hdl", "總膽固醇／高密度膽固醇比值", "")
            ]),
            group("心血管疾病檢驗", [("ldh", "乳酸脫氫酶 LDH", "U/L"), ("cpk", "肌酸磷化酶 CPK", "U/L")]),
            group("腫瘤標記", [
                ("afp", "甲型胎兒蛋白 AFP", "ng/mL"), ("cea", "胚胎致癌抗原 CEA", "ng/mL"),
                ("ca72-4", "胃癌標記 CA72-4", "U/mL"), ("ca19-9", "胰臟癌腫瘤標記 CA19-9", "U/mL")
            ]),
            group("尿液檢驗", [
                ("urine-ph", "酸鹼值 pH", ""), ("urine-glucose", "尿糖", ""), ("urine-protein", "尿蛋白", ""),
                ("urine-blood", "尿潛血", ""), ("urine-sg", "尿比重", ""), ("urine-ketones", "尿酮體", ""),
                ("urobilinogen", "尿膽素原", "EU/dL"), ("urine-bilirubin", "尿膽紅素", ""),
                ("nitrite", "尿亞硝酸鹽", ""), ("urine-leukocytes", "尿液白血球反應", ""),
                ("urine-color", "尿液顏色", ""), ("pc-ratio", "蛋白質／肌酸酐比值 P/C", "mg/g")
            ]),
            group("十年冠心病風險評估", [
                ("framingham", "弗萊明漢指數分數", ""), ("coronary-risk", "十年罹患冠心病機率", "%"),
                ("risk-age", "預估發生率相當年齡", "歲")
            ]),
            group("儀器檢查", [("chest-xray", "胸部 X 光", ""), ("ekg", "靜態心電圖", ""), ("abdominal-us", "腹部超音波", "")]),
            group("理學檢查", [
                ("head-neck", "頭頸部", ""), ("respiratory", "呼吸系統", ""), ("cardiovascular", "心臟血管系統", ""),
                ("digestive", "消化系統", ""), ("nervous", "神經系統", ""), ("musculoskeletal", "肌肉骨骼系統", ""),
                ("skin", "皮膚", ""), ("inquiry", "問診", "")
            ]),
            group("健檢資料與總評", [
                ("exam-date", "體檢日期", ""), ("history", "既往病史", ""), ("symptoms", "自覺症狀", ""),
                ("conclusion", "總評與建議", "")
            ])
        ].flatMap { $0 }
    }()
}

enum HealthReportReference: Codable {
    case range(String, String)
    case lessThan(String)
    case atMost(String)
    case greaterThan(String)
    case atLeast(String)
    case text(String)
    case cea
    case negative
    case urineColor
    case proteinCreatinine

    func label(unit: String) -> String {
        let suffix = unit == "%" ? unit : unit.isEmpty ? "" : " \(unit)"
        switch self {
        case let .range(lower, upper): return "\(lower)–\(upper)\(suffix)"
        case let .lessThan(value): return "< \(value)\(suffix)"
        case let .atMost(value): return "≤ \(value)\(suffix)"
        case let .greaterThan(value): return "> \(value)\(suffix)"
        case let .atLeast(value): return "≥ \(value)\(suffix)"
        case let .text(value): return value
        case .cea: return "非吸菸者 ≤ 5.0\(suffix)／吸菸者 ≤ 6.5\(suffix)"
        case .negative: return "陰性（−）"
        case .urineColor: return "黃色（Yellow）"
        case .proteinCreatinine: return "< 150\(suffix)（Normal）"
        }
    }

    func isOutside(_ result: String?, unit: String) -> Bool {
        guard let result else { return false }
        let value = result.folding(options: [.widthInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        switch self {
        case .text: return false
        case .negative:
            return value.range(of: #"^(?:陽性|positive|pos|\+{1,4}|[1-4]\+)(?:\s*\((?:\+{1,4}|[1-4]\+)\))?$"#,
                               options: [.regularExpression, .caseInsensitive]) != nil
        case .urineColor:
            return ["紅色", "粉紅色", "橘色", "橙色", "棕色", "褐色", "綠色", "藍色", "黑色",
                    "red", "pink", "orange", "brown", "green", "blue", "black"].contains(value.lowercased())
        case .proteinCreatinine where ["異常", "abnormal"].contains(value.lowercased()):
            return true
        default:
            break
        }

        var number = value
        if !unit.isEmpty, let suffix = number.range(of: unit, options: [.anchored, .backwards, .caseInsensitive]) {
            number.removeSubrange(suffix)
        }
        let qualifier = ["<=", ">=", "≤", "≥", "<", ">"].first(where: { number.hasPrefix($0) }) ?? ""
        guard let reading = HealthReports.decimalValue(String(number.dropFirst(qualifier.count))) else { return false }

        // A result with an inequality is flagged only when every possible value falls outside the range.
        func tooLow(_ text: String, inclusive: Bool) -> Bool {
            guard !qualifier.hasPrefix(">"), qualifier != "≥", let limit = HealthReports.decimalValue(text) else { return false }
            return reading < limit || (reading == limit && (!inclusive || qualifier == "<"))
        }
        func tooHigh(_ text: String, inclusive: Bool) -> Bool {
            guard !qualifier.hasPrefix("<"), qualifier != "≤", let limit = HealthReports.decimalValue(text) else { return false }
            return reading > limit || (reading == limit && (!inclusive || qualifier == ">"))
        }

        switch self {
        case let .range(lower, upper): return tooLow(lower, inclusive: true) || tooHigh(upper, inclusive: true)
        case let .lessThan(limit): return tooHigh(limit, inclusive: false)
        case let .atMost(limit): return tooHigh(limit, inclusive: true)
        case let .greaterThan(limit): return tooLow(limit, inclusive: false)
        case let .atLeast(limit): return tooLow(limit, inclusive: true)
        // The app has no smoking-status field. Highlight only above both printed limits.
        case .cea: return tooHigh("6.5", inclusive: true)
        case .proteinCreatinine: return tooHigh("150", inclusive: false)
        case .negative, .urineColor, .text: return false
        }
    }
}

protocol MeasurementReportCatalog {
    associatedtype RecordKey: Hashable & Codable
    static var items: [HealthReportItem] { get }
    static func isValidKey(_ key: RecordKey) -> Bool
    static func displayKey(_ key: RecordKey) -> String
}

enum AnnualHealthReportCatalog: MeasurementReportCatalog {
    static let items = HealthReportItem.standard
    static func isValidKey(_ key: Int) -> Bool { (1...9999).contains(key) }
    static func displayKey(_ key: Int) -> String { "\(key) 年" }
}

typealias HealthReports = MeasurementReports<AnnualHealthReportCatalog>

struct MeasurementReports<Catalog: MeasurementReportCatalog>: Codable {
    var customItems: [HealthReportItem] = []
    private(set) var results: [Catalog.RecordKey: [String: String]] = [:]
    private(set) var categoryOrder: [String]?
    private(set) var referenceOverrides: [String: HealthReportReference]?

    static var standardCategories: [String] { orderedCategories(Catalog.items.map(\.category)) }

    var items: [HealthReportItem] { Catalog.items + customItems }

    var categories: [String] {
        Self.orderedCategories((categoryOrder ?? []) + Self.standardCategories + customItems.map(\.category))
    }

    private static func orderedCategories(_ names: [String]) -> [String] {
        var seen = Set<String>()
        return names.filter { seen.insert($0).inserted }
    }

    func contains(name: String, in category: String, excluding id: String? = nil) -> Bool {
        items.contains { $0.id != id && $0.category == category && $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    func reference(for item: HealthReportItem) -> HealthReportReference? {
        referenceOverrides?[item.id] ?? item.reference
    }

    mutating func saveItem(_ item: HealthReportItem, reference: HealthReportReference?) {
        guard !contains(name: item.name, in: item.category, excluding: item.id) else { return }
        if !Catalog.items.contains(where: { $0.id == item.id }) {
            if let index = customItems.firstIndex(where: { $0.id == item.id }) {
                if customItems[index].category != item.category { categoryOrder = categories }
                customItems[index] = item
            } else {
                customItems.append(item)
            }
        }
        if let reference {
            if referenceOverrides == nil { referenceOverrides = [:] }
            referenceOverrides?[item.id] = reference
        } else {
            referenceOverrides?.removeValue(forKey: item.id)
            if referenceOverrides?.isEmpty == true { referenceOverrides = nil }
        }
    }

    mutating func removeItem(_ id: String) {
        guard customItems.contains(where: { $0.id == id }) else { return }
        categoryOrder = categories
        customItems.removeAll { $0.id == id }
        referenceOverrides?.removeValue(forKey: id)
        for key in Array(results.keys) { setResult("", itemID: id, on: key) }
    }

    mutating func setCategoryOrder(_ order: [String]) {
        categoryOrder = Self.orderedCategories(order + categories)
    }

    mutating func saveCategory(_ name: String, replacing previous: String?) {
        guard !name.isEmpty, !categories.contains(name) else { return }
        guard let previous else {
            categoryOrder = categories + [name]
            return
        }
        guard categories.contains(previous), !Self.standardCategories.contains(previous) else { return }
        categoryOrder = categories.map { $0 == previous ? name : $0 }
        for index in customItems.indices where customItems[index].category == previous {
            customItems[index].category = name
        }
    }

    mutating func removeCategory(_ category: String, movingTo destination: String?) {
        guard !Self.standardCategories.contains(category) else { return }
        let assigned = customItems.indices.filter { customItems[$0].category == category }
        if !assigned.isEmpty {
            guard let destination, destination != category, categories.contains(destination),
                  assigned.allSatisfy({ !contains(name: customItems[$0].name, in: destination) }) else { return }
            for index in assigned { customItems[index].category = destination }
        }
        categoryOrder = categories.filter { $0 != category }
    }

    mutating func setResult(_ value: String, itemID: String, on key: Catalog.RecordKey) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            results[key]?.removeValue(forKey: itemID)
            if results[key]?.isEmpty == true { results.removeValue(forKey: key) }
        } else {
            results[key, default: [:]][itemID] = trimmed
        }
    }

    static func decimalValue(_ text: String?) -> Decimal? {
        guard let value = text?.trimmingCharacters(in: .whitespacesAndNewlines),
              value.range(of: #"^[+-]?(?:[0-9]+(?:\.[0-9]+)?|\.[0-9]+)$"#, options: .regularExpression) != nil,
              let number = Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")), !number.isNaN
        else { return nil }
        return number
    }

    static func difference(_ current: String?, comparedTo previous: String?) -> String? {
        guard let lhs = decimalValue(current), let rhs = decimalValue(previous) else { return nil }
        let delta = lhs - rhs
        guard !delta.isNaN else { return nil }
        return (delta > 0 ? "+" : "") + NSDecimalNumber(decimal: delta).stringValue
    }

    var isValid: Bool {
        let ids = Set(items.map(\.id))
        guard ids.count == items.count, customItems.allSatisfy({
            !$0.id.isEmpty && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !$0.category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) else { return false }
        if let referenceOverrides, !Set(referenceOverrides.keys).isSubset(of: ids) { return false }
        if let categoryOrder, Set(categoryOrder).count != categoryOrder.count || categoryOrder.contains("") { return false }
        return results.allSatisfy { key, values in
            Catalog.isValidKey(key) && values.allSatisfy { ids.contains($0.key) && !$0.value.isEmpty }
        }
    }
}
