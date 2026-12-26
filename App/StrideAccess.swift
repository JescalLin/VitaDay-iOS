import Foundation
import Security

extension Hydration {
    func mobileDay(_ date: Date) -> [String:Any] {
        let options = presets.map { preset -> [String:Any] in
            ["id":preset.id.uuidString, "name":preset.name, "ml":preset.milliliters]
        }
        let rows = entries(on:date).reversed().map { entry -> [String:Any] in
            ["id":entry.id.uuidString, "name":entry.name, "ml":entry.milliliters,
             "time":entry.time.formatted(date:.omitted,time:.shortened)]
        }
        return ["day":Plan.key(date), "total":total(on:date), "goal":dailyGoal, "presets":options, "entries":rows]
    }
}

enum MobileVault {
    static func key(_ name: String, update: String?) throws -> String {
        guard ["garmin","openai"].contains(name) else { throw URLError(.unsupportedURL) }
        let item: [String: Any] = [kSecClass as String:kSecClassGenericPassword,
            kSecAttrService as String:"VitaDay.watch", kSecAttrAccount as String:name]
        if let update {
            let data = Data(update.utf8)
            if update.isEmpty {
                let status = SecItemDelete(item as CFDictionary)
                guard status == errSecSuccess || status == errSecItemNotFound else { throw URLError(.cannotWriteToFile) }
                return ""
            }
            let fields: [String: Any] = [kSecValueData as String:data,
                kSecAttrAccessible as String:kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
            var status = SecItemUpdate(item as CFDictionary, fields as CFDictionary)
            if status == errSecItemNotFound {
                status = SecItemAdd(item.merging(fields) { a,_ in a } as CFDictionary, nil)
            }
            guard status == errSecSuccess else { throw URLError(.cannotWriteToFile) }
            return ""
        }
        var query = item
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return "" }
        return String(decoding:data, as:UTF8.self)
    }
}

final class MobileTransport: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
    // A dedicated, non-redirecting request. The bridge never returns stored keys.
    static func askCoach(_ body: String) async throws -> [String:Any] {
        let token = try MobileVault.key("openai",update:nil)
        guard !token.isEmpty else { return ["status":0] }
        guard body.utf8.count <= 64000, let url = URL(string:"https://api.openai.com/v1/responses") else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url:url, timeoutInterval:70)
        request.httpMethod = "POST"
        request.setValue("Bearer " + token, forHTTPHeaderField:"Authorization")
        request.setValue("application/json", forHTTPHeaderField:"Content-Type")
        request.httpBody = Data(body.utf8)
        let session = URLSession(configuration:.ephemeral,delegate:MobileTransport(),delegateQueue:nil)
        defer { session.finishTasksAndInvalidate() }
        let (data,res) = try await session.data(for:request)
        let code = (res as? HTTPURLResponse)?.statusCode ?? -1
        guard code == 200, data.count <= 512000 else { return ["status":code] }
        return ["status":code,"body":String(decoding:data,as:UTF8.self)]
    }
    static func fetch(_ input: [String:Any]) async throws -> [String:Any] {
        guard let u = URL(string:input["url"] as? String ?? ""), u.scheme == "https",
              u.port == nil, u.user == nil, u.password == nil,
              let h = u.host, ["personal.connectapi.garmin.com","www.googleapis.com","www.youtube.com"].contains(h)
        else { throw URLError(.unsupportedURL) }
        var req = URLRequest(url:u, timeoutInterval:35)
        req.httpMethod = input["method"] as? String ?? "GET"
        if h == "personal.connectapi.garmin.com", let headers = input["headers"] as? [String:String] {
            req.setValue("*/*",forHTTPHeaderField:"Accept")
            req.setValue(headers["Authorization"],forHTTPHeaderField:"Authorization")
        }
        let session = URLSession(configuration:.ephemeral,delegate:MobileTransport(),delegateQueue:nil)
        defer { session.finishTasksAndInvalidate() }
        // The original activity can be a ZIP. Never decode that response as text.
        if h == "personal.connectapi.garmin.com", u.path.hasPrefix("/download-service/files/activity/") {
            let (bytes,res) = try await session.bytes(for:req)
            let status = (res as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else { return ["body":"","status":status] }
            let limit = 8 * 1024 * 1024
            guard res.expectedContentLength <= Int64(limit) else { throw URLError(.dataLengthExceedsMaximum) }
            var data = Data()
            for try await byte in bytes {
                guard data.count < limit else { throw URLError(.dataLengthExceedsMaximum) }
                data.append(byte)
            }
            return ["body":data.base64EncodedString(),"status":status]
        }
        let (data,res) = try await session.data(for:req)
        return ["body":String(decoding:data,as:UTF8.self),"status":(res as? HTTPURLResponse)?.statusCode ?? 0]
    }
}

extension Plan {
    func mobileSnapshot(connected: Bool) -> [String:Any] {
        let now = Date(), key = Self.key(now)
        var daily: [String:[String:Any]] = [:]
        for (d,fields) in corosHealth.days {
            for (src,dest) in ["HRV Avg":"hrv","Steps":"steps","Test RHR":"rhr","Recovery":"recovery","Average Stress":"stress",
                               "HR Avg":"avg","HR Min":"min","HR Max":"max","Short-Term Load":"short","Long-Term Load":"long"] {
                if let raw = fields[src], let v = Int(raw.replacingOccurrences(of:",", with:"").prefix(while: { $0.isNumber })) {
                    daily[d, default:[:]][dest] = v
                }
            }
            if let raw = fields["Load Ratio"], let ratio = COROSHealth.number(raw) {
                daily[d,default:[:]]["ratio"] = raw.contains("%") ? ratio / 100 : ratio
            }
            if let raw = fields["Normal Range"] {
                let bounds = raw.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
                if bounds.count == 2, bounds[0] < bounds[1] {
                    daily[d,default:[:]]["lo"] = bounds[0]
                    daily[d,default:[:]]["hi"] = bounds[1]
                }
            }
        }
        var evo: [String:Any] = [:]
        if let level = COROSHealth.number(corosHealth.current["Running Level"]) { evo["level"] = level }
        if let time = corosHealth.current["Marathon Prediction"] { evo["marathon"] = time }
        if let stamp = corosHealth.updated["跑步能力"] { evo["day"] = Self.key(stamp) }
        if let stamp = corosHealth.updated["目前恢復"], Self.key(stamp) == key,
           let r = corosHealth.current["Recovery"], let v = Int(r.prefix(while: { $0.isNumber })) {
            daily[key,default:[:]]["recovery"] = v
        }
        for x in corosTraining.sleep {
            if let v = x.totalMinutes { daily[x.date,default:[:]]["sleep"] = v }
            if let w = x.mainWindow { daily[x.date,default:[:]]["window"] = w }
            if let v = x.score { daily[x.date,default:[:]]["score"] = v }
            // COROS provides percentages for the main sleep, not stage durations.
            if let minutes = x.mainMinutes ?? x.mainPeriodMinutes, minutes > 0 {
                if let percent = x.lightPercent { daily[x.date,default:[:]]["light"] = (minutes * percent + 50) / 100 }
                if let percent = x.deepPercent { daily[x.date,default:[:]]["deep"] = (minutes * percent + 50) / 100 }
                if let percent = x.remPercent { daily[x.date,default:[:]]["rem"] = (minutes * percent + 50) / 100 }
            }
        }
        var acts: [String:Any] = [:], plans: [String:Any] = [:]
        for a in corosTraining.completed {
            var item: [String:Any] = ["day":a.date,"km":a.distanceKM ?? 0,"sec":a.durationSeconds ?? 0,"run":a.isRunning,"kind":a.name]
            if let load = a.trainingLoad { item["tl"] = load }
            if let sport = a.sportType { item["sport"] = sport }
            acts["c"+a.id] = item
        }
        for a in corosTraining.scheduled {
            plans["c"+a.id] = ["day":a.date,"km":a.distanceKM ?? 0,"name":a.name] as [String:Any]
        }
        let entries = record(now).entries
        let activeRound = challenges.last.flatMap { (r: Operation66) -> Operation66? in
            (1...Operation66.duration).contains(r.day(on: now)) ? r : nil
        }
        let bonus = activeRound.map { r in r.complete(r.day(on:now)) } ?? false
        let watch: [String:Any] = ["daily":daily,"activities":acts,"plan":plans,"evo":evo]
        var result: [String:Any] = ["coros":watch, "connected":connected, "weekly":workouts, "monthlyGoalKM":monthlyGoalKM ?? 0,
            "hydration":hydration.mobileDay(now), "water":hydration.total(on:now), "waterGoal":hydration.dailyGoal, "boost":bonus,
            "taken":entries.filter { $0.state == "taken" }.count, "scheduled":entries.count,
            "boostCount":activeRound.map { $0.checks[$0.day(on: now)]?.count ?? 0 } ?? 0,
            "boostTotal":activeRound?.tasks.count ?? 0,
            "supp":!entries.isEmpty && entries.allSatisfy { $0.state == "taken" },
            "races":races.map { ["name":$0.name,"day":$0.day] }]
        if let round = activeRound {
            let day = round.day(on:now)
            let tasks = round.tasks.indices.map { i -> [String:Any] in
                let m = round.mission(day,i)
                return ["title":m.title, "topic":m.topic, "minutes":m.minutes,
                        "done":round.checks[day]?.contains(i) == true,
                        "swap":round.voyage != nil && round.voyage?.pace != .hard]
            }
            let info: [String:Any] = ["id":round.id.uuidString, "day":day, "tasks":tasks,
                                      "completed":round.stats(through:day).total]
            result["round66"] = info
        }
        result["historyComplete"] = corosTraining.activityHistoryStart == COROSTraining.earliestActivityDay
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey:"Stride.lessons.v1"),
           let items = try? JSONSerialization.jsonObject(with:data) as? [[String:Any]] {
            result["legacy"] = items.compactMap { item -> [String:Any]? in
                guard let stamp = item["date"] as? Double, let url = item["url"] as? String,
                      let id = item["id"] as? String, let title = item["title"] as? String else { return nil }
                return ["id":id,"url":url,"date":Self.key(Date(timeIntervalSinceReferenceDate:stamp)),
                        "title":title,"series":item["series"] as? String ?? "","note":item["note"] as? String ?? "",
                        "checkedAt":item["checkedAt"] is NSNumber]
            }
        }
        if defaults.bool(forKey:"Stride.confirm"), let day = defaults.string(forKey:"Stride.date"),
           let km = Double(defaults.string(forKey:"Stride.km") ?? ""),
           let sec = StrideMetrics.seconds(defaults.string(forKey:"Stride.time") ?? "") {
            result["test"] = ["day":day,"km":km,"sec":sec] as [String:Any]
        }
        return result
    }
}
