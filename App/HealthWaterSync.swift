#if VITADAY_HEALTHKIT
import HealthKit
import SwiftUI

@MainActor
final class HealthWaterSync: ObservableObject {
    private let health = HKHealthStore()
    private let water = HKQuantityType(.dietaryWater)
    private let defaults = UserDefaults.standard
    private let sinceKey = "healthWater.since"
    private let lastWriteKey = "healthWater.lastWrite"
    private let enabledKey = "healthWater.enabled"
    private let exportedKey = "healthWater.exported"
    private let deletionsKey = "healthWater.deletions"

    @Published private(set) var enabled = false
    @Published private(set) var authorized = false
    @Published private(set) var message: String?
    @Published private(set) var requesting = false

    let available = HKHealthStore.isHealthDataAvailable()
    private var latest = Hydration()
    private var exported: Set<String> = []
    private var deletions: Set<String> = []
    private var pending = false
    @Published private(set) var syncing = false
    @Published private(set) var lastWrite: Date?
    private var since = Date.distantPast

    init() {
        enabled = defaults.bool(forKey: enabledKey)
        since = defaults.object(forKey: sinceKey) as? Date ?? .distantPast
        lastWrite = defaults.object(forKey: lastWriteKey) as? Date
        exported = Set(defaults.stringArray(forKey: exportedKey) ?? [])
        deletions = Set(defaults.stringArray(forKey: deletionsKey) ?? [])
        if enabled { refreshAuthorization() }
    }

    func connect(store: Store) async {
        guard available, !requesting else { return }
        message = nil
        requesting = true
        defer { requesting = false }
        do {
            try await health.requestAuthorization(toShare: [water], read: [])
            refreshAuthorization()
            guard authorized else {
                message = "請在「健康」App 的個人資料 → App 與服務 → VitaDay 開啟水份寫入權限。"
                return
            }
            if !enabled {
                // Disable pending shortcut exports only after HealthKit grants access.
                guard store.update({ $0.hydration.healthShortcutSince = nil }) else {
                    message = "無法儲存同步設定，請重試。"
                    return
                }
                lastWrite = nil
                defaults.removeObject(forKey: lastWriteKey)
                since = Date()
                defaults.set(since, forKey: sinceKey)
            }
            enabled = true
            defaults.set(true, forKey: enabledKey)
            sync(store.plan.hydration)
        } catch {
            if error.localizedDescription.contains("com.apple.developer.healthkit") {
                message = "安裝時未保留 HealthKit 權限。飲水仍會存到本機，請使用「水份同步捷徑」。"
            } else {
                message = "無法連結 Apple 健康：\(error.localizedDescription)"
            }
        }
    }

    func disconnect() {
        enabled = false
        defaults.set(false, forKey: enabledKey)
        message = nil
    }

    func sync(_ hydration: Hydration) {
        latest = hydration
        guard enabled else { return }
        refreshAuthorization()
        guard authorized else {
            message = "無法寫入「健康」。請檢查水份權限，或停止直接同步後使用捷徑。"
            return
        }
        pending = true
        guard !syncing else { return }
        syncing = true
        Task {
            defer { syncing = false }
            while pending && enabled && authorized {
                pending = false
                do {
                    try await apply()
                    if enabled { message = nil }
                } catch {
                    refreshAuthorization()
                    if enabled { message = "水份同步失敗：\(error.localizedDescription)" }
                }
            }
        }
    }

    func stageDeletion(_ id: UUID) {
        guard enabled, exported.contains(id.uuidString) || syncing else { return }
        deletions.insert(id.uuidString)
        defaults.set(Array(deletions), forKey: deletionsKey)
        sync(latest)
    }

    func retry() {
        sync(latest)
    }

    private func refreshAuthorization() {
        let allowed = available && health.authorizationStatus(for: water) == .sharingAuthorized
        if authorized != allowed { authorized = allowed }
    }

    private func apply() async throws {
        let liveIDs = Set(latest.records.values.joined().map { $0.id.uuidString })
        // A locally restored entry takes precedence over an outstanding deletion.
        deletions.subtract(liveIDs)
        // A shortcut or another app owns its samples. Delete only confirmed writes.
        deletions.formIntersection(exported)
        let removed = deletions.sorted().prefix(200)
        if !removed.isEmpty {
            let ids = removed.map(syncID)
            let predicate = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: ids)
            _ = try await health.deleteObjects(of: water, predicate: predicate)
            deletions.subtract(removed)
            exported.subtract(removed)
            defaults.set(Array(exported), forKey: exportedKey)
            if enabled, !deletions.isEmpty { pending = true }
        }
        defaults.set(Array(deletions), forKey: deletionsKey)

        guard enabled, authorized else { return }
        var batchIDs = Set<String>()
        var samples: [HKQuantitySample] = []
        for entry in latest.directWaterBatch(since: since, exported: exported) {
            let id = entry.id.uuidString
            batchIDs.insert(id)
            let quantity = HKQuantity(unit: .liter(), doubleValue: Double(entry.milliliters) / 1_000)
            samples.append(HKQuantitySample(type: water, quantity: quantity, start: entry.time, end: entry.time,
                                            metadata: [HKMetadataKeySyncIdentifier: syncID(id), HKMetadataKeySyncVersion: 1]))
        }
        guard !samples.isEmpty else { return }
        try await health.save(samples)
        exported.formUnion(batchIDs)
        lastWrite = Date()
        defaults.set(lastWrite, forKey: lastWriteKey)
        defaults.set(Array(exported), forKey: exportedKey)
        if enabled, samples.count == 200 { pending = true }
    }

    private func syncID(_ id: String) -> String { "VitaDay.water.\(id)" }
}

struct HealthWaterSection: View {
    @EnvironmentObject private var store: Store
    @ObservedObject var sync: HealthWaterSync

    var body: some View {
        Section {
            if !sync.available {
                Text("這台裝置無法使用 Apple 健康。").foregroundStyle(.secondary)
            } else {
                if !sync.enabled && !sync.requesting {
                    HealthWaterShortcutLink()
                }
                if sync.enabled && sync.authorized {
                    Label("已連結 · 水份", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Color.ritualGreen)
                    if sync.syncing {
                        ProgressView("正在同步飲水紀錄")
                    } else if let date = sync.lastWrite {
                        LabeledContent("上次寫入", value: date.formatted(date: .abbreviated, time: .shortened))
                    } else {
                        Text("等候下一筆飲水紀錄").foregroundStyle(.secondary)
                    }
                } else {
                    Button {
                        Task { await sync.connect(store: store) }
                    } label: {
                        Label(sync.enabled ? "重新授權水份寫入" : "直接同步到 Apple 健康", systemImage: "heart.fill")
                    }
                    .disabled(sync.requesting || sync.syncing)
                }
                if let message = sync.message {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                    if sync.enabled && sync.authorized {
                        Button("重試同步") { sync.retry() }.disabled(sync.syncing)
                    }
                }
                if sync.enabled {
                    Button("停止直接同步") { sync.disconnect() }
                        .disabled(sync.requesting || sync.syncing)
                }
            }
        } header: {
            Text("Apple 健康")
        } footer: {
            if sync.enabled {
                Text("只寫入水份。小工具打卡會在下次開啟 VitaDay 時補傳。刪除紀錄時，會一併刪除這個 App 直接寫入的對應樣本。")
            } else {
                Text("SideStore 安裝請使用「水份同步捷徑」。直接同步需要 HealthKit 簽署權限，開啟後只送出新打卡並暫停捷徑同步。")
            }
        }
    }
}
#endif
