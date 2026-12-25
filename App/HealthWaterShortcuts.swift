import AppIntents
import Foundation

func shortcutWaterRecords(_ hydration: Hydration) -> [HealthWaterRecord] {
    let defaults = UserDefaults.standard
#if VITADAY_HEALTHKIT
    guard !defaults.bool(forKey: "healthWater.enabled") else { return [] }
#endif
    let directIDs = Set(defaults.stringArray(forKey: "healthWater.exported") ?? [])
    return hydration.pendingHealthWater.filter { !directIDs.contains($0.entry.id.uuidString) }
}

struct ShortcutWaterRecord: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "VitaDay 飲水紀錄"
    static let defaultQuery = ShortcutWaterQuery()

    let id: String

    @Property(title: "毫升數") var milliliters: Int
    @Property(title: "飲水時間") var timestamp: Date

    init(record: HealthWaterRecord) {
        id = record.id
        milliliters = record.entry.milliliters
        timestamp = record.entry.time
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(milliliters) mL", subtitle: "\(timestamp.formatted())")
    }
}

struct ShortcutWaterQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [ShortcutWaterRecord] {
        let hydration = try PlanRepository.app().openForApp().hydration
        let records = Dictionary(uniqueKeysWithValues: shortcutWaterRecords(hydration).map { ($0.id, $0) })
        return identifiers.compactMap { id in
            guard let record = records[id] else { return nil }
            return ShortcutWaterRecord(record: record)
        }
    }
}

struct PendingHealthWaterIntent: AppIntent {
    static let title: LocalizedStringResource = "取得待同步飲水紀錄"
    static let description = IntentDescription("讀取已開啟同步且尚未標記為已寫入健康的 VitaDay 飲水紀錄。")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    func perform() async throws -> some IntentResult & ReturnsValue<[ShortcutWaterRecord]> {
        let hydration = try PlanRepository.app().openForApp().hydration
        return .result(value: shortcutWaterRecords(hydration).map(ShortcutWaterRecord.init(record:)))
    }
}

struct ConfirmHealthWaterIntent: AppIntent {
    static let title: LocalizedStringResource = "標記飲水已同步"
    static let description = IntentDescription("只在健康成功寫入後執行，避免同一筆飲水在下次同步時再次送出。")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "飲水紀錄") var record: ShortcutWaterRecord

    static var parameterSummary: some ParameterSummary {
        Summary("標記 \(\.$record) 已同步")
    }

    func perform() async throws -> some IntentResult {
        try PlanRepository.app().update { plan in
            guard plan.hydration.confirmHealthWater(id: record.id) else {
                throw ShortcutWaterError.recordUnavailable
            }
        }
        return .result()
    }
}

private enum ShortcutWaterError: LocalizedError {
    case recordUnavailable

    var errorDescription: String? { "找不到這筆可供捷徑同步的 VitaDay 飲水紀錄。" }
}
