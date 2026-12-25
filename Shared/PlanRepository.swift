import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif
#if canImport(OSLog)
import OSLog
#endif

enum PlanRepositoryError: LocalizedError {
    case sharedContainerUnavailable
    case notInitialized
    case invalidPlan
    case recoveryRequired
    case changedDrink

    var errorDescription: String? {
        switch self {
        case .sharedContainerUnavailable: "小工具無法存取共用資料。"
        case .notInitialized: "請先開啟 VitaDay。"
        case .invalidPlan: "資料格式不正確。"
        case .recoveryRequired: "找不到本機資料。請從自動備份還原。"
        case .changedDrink: "飲品設定已變更，請重新選擇。"
        }
    }
}

struct PlanRepository {
    static let healthKind = "VitaDayCOROSHealth"
    static let raceKind = "VitaDayRace"
    static let trainingKind = "VitaDayTraining"
    static let challengeKind = "VitaDayChallenge"
    static let mileageKind = "VitaDayMileage"
    static let widgetKind = "DailyRitualCheckIn"
    static let hydrationWidgetKind = "VitaDayHydration"
    private static let storagePath = "DailyRitual/Local"
    #if canImport(OSLog)
    private static let logger = Logger(subsystem: "com.dailyritual.personal", category: "PlanBackups")
    #endif
    private let directory: URL
    private var legacyFile: URL? = nil
    private var file: URL { directory.appendingPathComponent("plan.json") }
    private var backups: PlanBackups { PlanBackups(directory: directory.appendingPathComponent("Backups", isDirectory: true)) }

    init(directory: URL) {
        self.directory = directory
    }

    #if os(iOS)
    static func app() throws -> Self {
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        let privateDirectory = support.appendingPathComponent(storagePath, isDirectory: true)
        guard var shared = try? Self.widget() else { return Self(directory: privateDirectory) }
        shared.legacyFile = privateDirectory.appendingPathComponent("plan.json")
        return shared
    }

    static func widget() throws -> Self {
        let bundle = Bundle.main
        guard let group = bundle.object(forInfoDictionaryKey: "RitualAppGroup") as? String, group.hasPrefix("group.") else {
            throw PlanRepositoryError.sharedContainerUnavailable
        }
        var groups = [group]
        let signedGroups = bundle.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        groups += signedGroups.filter { candidate in
            guard candidate.hasPrefix(group + ".") else { return false }
            return isTeamID(candidate.dropFirst(group.count + 1))
        }

        // Some signers only write ALTAppGroups to the host app's Info.plist.
        if let originalID = bundle.object(forInfoDictionaryKey: "RitualAppBundleID") as? String,
           let signedID = bundle.bundleIdentifier, signedID.hasPrefix(originalID + "."),
           let teamID = signedID.dropFirst(originalID.count + 1).split(separator: ".").first(where: isTeamID) {
            groups.append("\(group).\(teamID)")
        }

        var checked = Set<String>()
        for id in groups where checked.insert(id).inserted {
            if let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) {
                return Self(directory: container.appendingPathComponent(storagePath, isDirectory: true))
            }
        }
        throw PlanRepositoryError.sharedContainerUnavailable
    }

    private static func isTeamID(_ value: Substring) -> Bool {
        value.utf8.count == 10 && value.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0) }
    }

    #endif

    func openForApp() throws -> Plan {
        let manager = FileManager.default
        #if os(iOS)
        var folder = directory
        try manager.createDirectory(at: folder, withIntermediateDirectories: true,
                                    attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        var properties = URLResourceValues()
        properties.isExcludedFromBackup = true
        try folder.setResourceValues(properties)
        #else
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        #endif

        return try withLock {
            if let data = try readData(file) {
                let plan = try Self.decode(data)
                recordBackup(data)
                return plan
            }
            guard try backups.snapshots().isEmpty else { throw PlanRepositoryError.recoveryRequired }
            let legacyData = try legacyFile.flatMap { try readData($0) }
            let initial = try legacyData.map(Self.decode) ?? Plan()
            try commit(Self.encode(initial))
            return initial
        }
    }

    func load() throws -> Plan {
        // Atomic replacement makes a read safe without acquiring the writer lock.
        guard let data = try readData(file) else { throw PlanRepositoryError.notInitialized }
        return try Self.decode(data)
    }

    @discardableResult
    func update(_ action: (inout Plan) throws -> Void) throws -> Plan {
        try withLock {
            var plan = try load()
            try action(&plan)
            try commit(Self.encode(plan))
            return plan
        }
    }

    func replace(with plan: Plan) throws -> Plan {
        try withLock {
            let replacement = try Self.encode(plan)
            let previous = try readData(file)
            if let previous, previous != replacement, (try? Self.decode(previous)) != nil {
                try backups.preserveBeforeReplacement(previous)
            }
            try commit(replacement)
            return plan
        }
    }

    func backupSnapshots() throws -> [PlanBackups.Snapshot] {
        try withLock { try backups.snapshots() }
    }

    func backupData(for snapshot: PlanBackups.Snapshot) throws -> Data {
        try backups.contents(of: snapshot)
    }

    static func decode(_ data: Data) throws -> Plan {
        let plan = try JSONDecoder().decode(Plan.self, from: data)
        guard plan.isValid else { throw PlanRepositoryError.invalidPlan }
        return plan
    }

    private func readData(_ url: URL) throws -> Data? {
        do {
            return try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return nil
        }
    }

    static func encode(_ plan: Plan) throws -> Data {
        guard plan.isValid else { throw PlanRepositoryError.invalidPlan }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(plan)
    }

    private func commit(_ data: Data) throws {
        #if os(iOS)
        try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try data.write(to: file, options: .atomic)
        #endif
        recordBackup(data)
    }

    private func recordBackup(_ data: Data) {
        do {
            try backups.record(data)
        } catch {
            // The live plan was saved successfully. Retry the backup on the next save or app launch.
            #if canImport(OSLog)
            Self.logger.error("Could not save the JSON backup: \(error.localizedDescription, privacy: .private)")
            #endif
        }
    }

    private func withLock<T>(_ action: () throws -> T) throws -> T {
        // Keep the lock in a separate file so replacing plan.json cannot invalidate it.
        let lockPath = directory.appendingPathComponent("plan.lock").path
        let descriptor = open(lockPath, O_CREAT | O_RDWR, mode_t(0o600))
        guard descriptor >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        defer { close(descriptor) }
        while flock(descriptor, LOCK_EX) != 0 {
            let code = errno
            if code != EINTR { throw NSError(domain: NSPOSIXErrorDomain, code: Int(code)) }
        }
        return try action()
    }
}
