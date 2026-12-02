#if VITADAY_HEALTHKIT
import HealthKit
import SwiftUI

@MainActor
final class HealthWaterSync: ObservableObject {
    private let health = HKHealthStore()
    private let water = HKQuantityType(.dietaryWater)
    private let defaults = UserDefaults.standard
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
    private var syncing = false

    init() {
        enabled = defaults.bool(forKey: enabledKey)
        exported = Set(defaults.stringArray(forKey: exportedKey) ?? [])
        deletions = Set(defaults.stringArray(forKey: deletionsKey) ?? [])
        refreshAuthorization()
    }

    func connect() async {
        guard available, !requesting else { return }
        requesting = true
        defer { requesting = false }
        do {
            try await health.requestAuthorization(toShare: [water], read: [])
            refreshAuthorization()
            guard authorized else {
                message = "請在「健康」App 的個人資料 → App 與服務 → VitaDay 開啟水分寫入權限。"
                return
            }
            enabled = true
            defaults.set(true, forKey: enabledKey)
            sync(latest)
        } catch {
            if error.localizedDescription.contains("com.apple.developer.healthkit") {
                message = "目前安裝的 VitaDay 缺少 HealthKit 簽署權限。請安裝含有 HealthKit 權限的 VitaDay 簽署版。"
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
        refreshAuthorization()
        guard enabled, authorized else { return }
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
                    if enabled { message = "水分同步失敗：\(error.localizedDescription)" }
                }
            }
        }
    }

    func stageDeletion(_ id: UUID) {
        guard enabled else { return }
        deletions.insert(id.uuidString)
        defaults.set(Array(deletions), forKey: deletionsKey)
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
        for entry in latest.records.values.joined() {
            let id = entry.id.uuidString
            guard !exported.contains(id), batchIDs.insert(id).inserted else { continue }
            let quantity = HKQuantity(unit: .liter(), doubleValue: Double(entry.milliliters) / 1_000)
            samples.append(HKQuantitySample(type: water, quantity: quantity, start: entry.time, end: entry.time,
                                            metadata: [HKMetadataKeySyncIdentifier: syncID(id), HKMetadataKeySyncVersion: 1]))
            if samples.count == 200 { break }
        }
        guard !samples.isEmpty else { return }
        try await health.save(samples)
        exported.formUnion(batchIDs)
        defaults.set(Array(exported), forKey: exportedKey)
        if enabled, samples.count == 200 { pending = true }
    }

    private func syncID(_ id: String) -> String { "VitaDay.water.\(id)" }
}

struct HealthWaterSection: View {
    @ObservedObject var sync: HealthWaterSync

    var body: some View {
        Section {
            if !sync.available {
                Text("這台裝置無法使用 Apple 健康。").foregroundStyle(.secondary)
            } else {
                if sync.enabled && sync.authorized {
                    Label("已連結水分", systemImage: "checkmark.circle.fill")
                    Button("停止同步到健康") { sync.disconnect() }
                } else {
                    Button(sync.enabled ? "重新授權水分寫入" : "同步飲水到 Apple 健康") {
                        Task { await sync.connect() }
                    }
                    .disabled(sync.requesting)
                    if sync.enabled {
                        Button("停止同步到健康") { sync.disconnect() }
                    }
                }
                if let message = sync.message {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                    if sync.enabled && sync.authorized {
                        Button("重試同步") { sync.retry() }
                    }
                }
            }
        } header: {
            Text("Apple 健康")
        } footer: {
            Text("開啟後會將 VitaDay 飲水紀錄的毫升數寫入健康的「水分」。小工具打卡會在下次開啟 VitaDay 時補上。")
        }
    }
}
#endif
