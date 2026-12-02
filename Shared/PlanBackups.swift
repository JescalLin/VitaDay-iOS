import Foundation

struct PlanBackups {
    struct Snapshot: Identifiable {
        let filename: String
        let day: String?
        let modifiedAt: Date?

        var id: String { filename }
    }

    static let dailyLimit = 7
    private static let beforeReplacement = "VitaDay-before-replacement.json"
    let directory: URL

    func snapshots() throws -> [Snapshot] {
        do {
            let files = try FileManager.default.contentsOfDirectory(at: directory,
                includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey], options: [.skipsHiddenFiles])
            return try files.compactMap { url -> Snapshot? in
                let filename = url.lastPathComponent
                guard filename.hasPrefix("VitaDay-"), url.pathExtension == "json" else { return nil }
                let key = String(url.deletingPathExtension().lastPathComponent.dropFirst("VitaDay-".count))
                let isBeforeReplacement = filename == Self.beforeReplacement
                guard isBeforeReplacement || Plan.isDateKey(key) else { return nil }
                let values = try url.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey])
                guard values.isRegularFile == true else { return nil }
                return Snapshot(filename: filename, day: isBeforeReplacement ? nil : key,
                                modifiedAt: values.contentModificationDate)
            }.sorted { $0.filename > $1.filename }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return []
        }
    }

    func contents(of snapshot: Snapshot) throws -> Data {
        try Data(contentsOf: directory.appendingPathComponent(snapshot.filename))
    }

    func record(_ data: Data, on date: Date = Date()) throws {
        let daily = try snapshots().filter { $0.day != nil }
        let day = Plan.key(date)
        let previous = daily.first { $0.day == day } ?? daily.first
        let alreadySaved = previous.flatMap { try? contents(of: $0) } == data
        let filename = "VitaDay-\(day).json"
        if !alreadySaved { try write(data, named: filename) }

        // Preserve the snapshot we just wrote even if the device date moved backwards.
        var filenames = daily.map(\.filename)
        if !alreadySaved {
            filenames.removeAll { $0 == filename }
            filenames.insert(filename, at: 0)
        }
        for old in filenames.dropFirst(Self.dailyLimit) {
            try FileManager.default.removeItem(at: directory.appendingPathComponent(old))
        }
    }

    func preserveBeforeReplacement(_ data: Data) throws {
        try write(data, named: Self.beforeReplacement)
    }

    private func write(_ data: Data, named filename: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(filename)
#if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
#else
        try data.write(to: url, options: .atomic)
#endif
    }
}
