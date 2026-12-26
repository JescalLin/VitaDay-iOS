import Foundation

enum MobileSummary {
    static var location: URL? {
        let bundle = Bundle.main
        guard let group = bundle.object(forInfoDictionaryKey:"RitualAppGroup") as? String else { return nil }
        let ids = [group] + ((bundle.object(forInfoDictionaryKey:"ALTAppGroups") as? [String]) ?? []).filter { $0.hasPrefix(group + ".") }
        for id in ids {
            if let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:id) {
                return dir.appendingPathComponent("mobile-snapshot.json")
            }
        }
        return nil
    }
    static func write(_ snapshot: [String:Any]) {
        guard let url = location, let d = try? JSONSerialization.data(withJSONObject:snapshot) else { return }
        try? d.write(to:url,options:.atomic)
    }
    static func checked(on date: Date) -> Bool {
        guard let url = location, let data = try? Data(contentsOf:url),
              let values = try? JSONSerialization.jsonObject(with:data) as? [String:Any] else { return false }
        return values["workoutDone"] as? String == Plan.key(date)
    }
    static func applying(to original: Plan) -> Plan {
        guard let url = location, let bytes = try? Data(contentsOf:url),
              let o = try? JSONSerialization.jsonObject(with:bytes) as? [String:Any] else { return original }
        var p = original
        if let disabled = o["hidden"] as? [String] {
            if disabled.contains("water") { p.hydration.presets = []; p.hydration.records = [:] }
            if disabled.contains("boost") { p.challenges = [] }
            if disabled.contains("supp") { p.supplements = []; p.records = [:] }
        }
        if let source = o["source"] as? String, source != "COROS" {
            p.corosTraining = COROSTraining()
            p.corosHealth = COROSHealth()
            if let rows = o["daily"] as? [String:[String:Any]] {
                for (d,fields) in rows {
                    var health = [String:String]()
                    for (key,label) in ["rhr":"Test RHR","hrv":"HRV Avg","recovery":"Recovery"] {
                        if let x = fields[key] as? NSNumber { health[label] = x.stringValue }
                    }
                    p.corosHealth.days[d] = health
                }
            }
        }
        if let runs = o["runs"] as? [[String:Any]] {
            for x in runs {
                if let d = x["day"] as? String, let km = x["km"] as? Double {
                    p.corosTraining.completed.append(COROSWorkout(id:UUID().uuidString,date:d,name:"跑步",distanceKM:km,sportType:100))
                }
            }
        }
        if let items = o["schedule"] as? [String:String] {
            for (d,name) in items {
                p.corosTraining.scheduled.removeAll { $0.date == d }
                p.corosTraining.scheduled.append(COROSWorkout(id:d,date:d,name:name))
            }
        }
        return p
    }
}
