import Foundation

struct HealthReportItem: Codable, Identifiable {
    let id: String
    let category: String
    let name: String
    let unit: String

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

struct HealthReports: Codable {
    var customItems: [HealthReportItem] = []
    private(set) var results: [Int: [String: String]] = [:]

    var items: [HealthReportItem] { HealthReportItem.standard + customItems }

    var categories: [String] {
        var seen = Set<String>()
        return items.map(\.category).filter { seen.insert($0).inserted }
    }

    func contains(name: String, in category: String) -> Bool {
        items.contains { $0.category == category && $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    mutating func setResult(_ value: String, itemID: String, year: Int) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            results[year]?.removeValue(forKey: itemID)
            if results[year]?.isEmpty == true { results.removeValue(forKey: year) }
        } else {
            results[year, default: [:]][itemID] = trimmed
        }
    }

    static func difference(_ current: String?, comparedTo previous: String?) -> String? {
        func number(_ value: String?) -> Decimal? {
            guard let value,
                  value.range(of: #"^[+-]?(?:[0-9]+(?:\.[0-9]+)?|\.[0-9]+)$"#, options: .regularExpression) != nil
            else { return nil }
            return Decimal(string: value, locale: Locale(identifier: "en_US_POSIX"))
        }
        guard let lhs = number(current), let rhs = number(previous) else { return nil }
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
        return results.allSatisfy { year, values in
            (1...9999).contains(year) && values.allSatisfy { ids.contains($0.key) && !$0.value.isEmpty }
        }
    }
}
