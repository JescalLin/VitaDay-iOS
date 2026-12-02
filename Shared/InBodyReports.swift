import Foundation

typealias InBodyReports = MeasurementReports<InBodyReportCatalog>

enum InBodyReportCatalog: MeasurementReportCatalog {
    static func isValidKey(_ key: String) -> Bool { Plan.isDateKey(key) }
    static func displayKey(_ key: String) -> String { Plan.displayDate(key) }

    // Common adult InBody outputs and optional InBody 770 research parameters.
    static let items: [HealthReportItem] = {
        func group(_ category: String, _ rows: [(String, String, String)]) -> [HealthReportItem] {
            rows.map { HealthReportItem(id: "inbody-\($0.0)", category: category, name: $0.1, unit: $0.2) }
        }
        let segments = [
            ("right-arm", "右臂"), ("left-arm", "左臂"), ("trunk", "軀幹"),
            ("right-leg", "右腿"), ("left-leg", "左腿")
        ]
        func segmentRows(_ id: String, _ metric: String, _ unit: String) -> [(String, String, String)] {
            segments.map { ("\($0.0)-\(id)", "\($0.1)\(metric)", unit) }
        }

        return [
            group("身體組成與肌肉脂肪", [
                ("height", "身高", "cm"), ("weight", "體重", "kg"),
                ("skeletal-muscle", "骨骼肌重 SMM", "kg"), ("fat-mass", "體脂肪重", "kg"),
                ("fat-free-mass", "除脂體重 FFM", "kg"), ("soft-lean-mass", "軟組織除脂重 SLM", "kg"),
                ("protein", "蛋白質重", "kg"), ("minerals", "礦物質重", "kg")
            ]),
            group("體脂與肥胖分析", [
                ("bmi", "身體質量指數 BMI", "kg/m²"), ("body-fat", "體脂肪率 PBF", "%"),
                ("visceral-fat-area", "內臟脂肪面積 VFA", "cm²"), ("visceral-fat-level", "內臟脂肪等級", "級"),
                ("waist-hip-ratio", "腰臀比 WHR", ""), ("waist", "腰圍", "cm"), ("obesity-degree", "肥胖度", "%")
            ]),
            group("全身水分", [
                ("total-body-water", "總體水分 TBW", "L"), ("intracellular-water", "細胞內水分 ICW", "L"),
                ("extracellular-water", "細胞外水分 ECW", "L"), ("ecw-ratio", "細胞外水分比 ECW/TBW", ""),
                ("water-ffm", "總體水分／除脂體重 TBW/FFM", "%")
            ]),
            group("部位別除脂分析", segmentRows("lean-mass", "除脂重", "kg") +
                  segmentRows("lean-percent", "除脂重相對比例", "%")),
            group("部位別脂肪分析", segmentRows("fat-mass", "脂肪重", "kg") +
                  segmentRows("fat-percent", "脂肪重相對比例", "%")),
            group("部位別水分分析", segmentRows("total-water", "總水分", "L") +
                  segmentRows("intracellular-water", "細胞內水分", "L") +
                  segmentRows("extracellular-water", "細胞外水分", "L") +
                  segmentRows("ecw-ratio", "細胞外水分比", "")),
            group("相位角", [("phase-angle", "全身相位角（50 kHz）", "°")] +
                  segmentRows("phase-angle", "相位角（50 kHz）", "°")),
            group("InBody 評分與體重控制", [
                ("score", "InBody 評分", "分"), ("target-weight", "目標體重", "kg"),
                ("weight-control", "體重控制量", "kg"), ("fat-control", "脂肪控制量", "kg"),
                ("muscle-control", "肌肉控制量", "kg")
            ]),
            group("代謝與研究指標", [
                ("bmr", "基礎代謝率 BMR", "kcal"), ("smi", "骨骼肌指數 SMI", "kg/m²"),
                ("ffmi", "去脂體重指數 FFMI", "kg/m²"), ("fmi", "脂肪質量指數 FMI", "kg/m²"),
                ("bcm", "身體細胞量 BCM", "kg"), ("bone-mineral", "骨礦物質含量 BMC", "kg"),
                ("arm-circumference", "上臂圍", "cm"), ("arm-muscle-circumference", "上臂肌肉圍", "cm")
            ])
        ].flatMap { $0 }
    }()
}
