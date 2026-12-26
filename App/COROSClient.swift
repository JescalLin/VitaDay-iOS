import CryptoKit
import Foundation
import Security

enum COROSClient {
    private static let gateway = URL(string: "https://mcp.coros.com")!
    private static let redirectURI = "http://127.0.0.1:43123/callback"
    private static let scope = "openid offline_access mcp.tools"
    private static let supportedHosts = ["mcp.coros.com", "mcpus.coros.com", "mcpeu.coros.com", "mcpcn.coros.com"]
    private static let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)

    struct Login {
        let issuer: URL
        let clientID: String
        let verifier: String
        let state: String
        let sessionID: String
        let pollToken: String
        let loginURL: URL
    }

    struct Import {
        let dates: ClosedRange<String>
        let activityDates: ClosedRange<String>
        let sleepDates: ClosedRange<String>
        let schedule: [COROSWorkout]?
        let activities: [COROSWorkout]?
        let sleep: [COROSSleep]?

        var missingSections: [String] {
            [schedule == nil ? "課表" : nil, activities == nil ? "活動" : nil, sleep == nil ? "睡眠" : nil]
                .compactMap { $0 }
        }
    }

    struct Connection {
        let url: URL
        let headers: [String: String]
    }

    struct DateBatch<Record> {
        let dates: ClosedRange<String>
        let records: [Record]
    }

    private struct Credentials: Codable {
        let issuer: URL
        let clientID: String
        let accessToken: String
        let refreshToken: String
        let expires: Date
    }

    enum Failure: LocalizedError {
        case service(Int), invalidReply, authorizationExpired, keychain
        case activityLimitReached(String)

        var errorDescription: String? {
            switch self {
            case .service(let status): "無法連線至 COROS（HTTP \(status)）。"
            case .invalidReply: "COROS 回傳了無法辨識的資料。"
            case .authorizationExpired: "COROS 授權已失效，請重新連結。"
            case .keychain: "無法在這台裝置儲存 COROS 授權。"
            case .activityLimitReached(let date): "\(Plan.displayDate(date)) 的活動達到 COROS 單次回傳上限。"
            }
        }
    }

    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    static var connected: Bool { credentials() != nil }

    static func beginLogin() async throws -> Login {
        // Use the regional issuer returned by COROS's official gateway.
        let (discovery, _) = try await json(gateway.appending(path: ".well-known/openid-configuration"))
        guard let issuerText = discovery["issuer"] as? String, let issuer = URL(string: issuerText),
              trustedIssuer(issuer) else { throw Failure.invalidReply }
        let (client, _) = try await json(issuer.appending(path: "connect/register"), body: [
            "client_name": "VitaDay", "redirect_uris": [redirectURI],
            "grant_types": ["authorization_code", "refresh_token"], "response_types": ["code"],
            "scope": scope, "token_endpoint_auth_method": "none"
        ])
        guard let clientID = client["client_id"] as? String, !clientID.isEmpty else { throw Failure.invalidReply }
        let (login, _) = try await json(issuer.appending(path: "api/v1/cli/login-sessions"), body: ["clientId": clientID])
        guard let urlText = login["loginUrl"] as? String, let url = URL(string: urlText),
              url.scheme == "https", url.user == nil, url.password == nil,
              let host = url.host, host == "coros.com" || host.hasSuffix(".coros.com"),
              let sessionID = login["sessionId"] as? String, !sessionID.isEmpty,
              sessionID.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }),
              let pollToken = login["pollToken"] as? String, !pollToken.isEmpty else { throw Failure.invalidReply }
        return Login(issuer: issuer, clientID: clientID, verifier: try randomValue(),
                     state: try randomValue(), sessionID: sessionID, pollToken: pollToken, loginURL: url)
    }

    static func finishLogin(_ login: Login) async throws -> Bool {
        let claimURL = login.issuer.appending(path: "api/v1/cli/login-sessions/\(login.sessionID)/claim")
        let (claim, _) = try await json(claimURL, method: "POST", headers: ["X-Poll-Token": login.pollToken])
        if claim["status"] as? String == "pending" { return false }
        guard claim["status"] as? String == "authorized", let ticket = claim["loginTicket"] as? String else {
            throw Failure.authorizationExpired
        }
        let challenge = base64URL(Data(SHA256.hash(data: Data(login.verifier.utf8))))
        let authorize = withQuery(login.issuer.appending(path: "oauth2/authorize"), [
            "response_type": "code", "client_id": login.clientID, "redirect_uri": redirectURI, "scope": scope,
            "code_challenge": challenge, "code_challenge_method": "S256", "state": login.state,
            "resource": login.issuer.appending(path: "mcp").absoluteString, "login_ticket": ticket
        ])
        // COROS returns the loopback callback in Location. Read it locally without following it.
        let (_, response) = try await request(authorize)
        guard [302, 303].contains(response.statusCode),
              let location = response.value(forHTTPHeaderField: "Location"),
              let callback = URLComponents(string: location), callback.scheme == "http",
              callback.host == "127.0.0.1", callback.port == 43123, callback.path == "/callback",
              callback.queryItems?.first(where: { $0.name == "state" })?.value == login.state,
              let code = callback.queryItems?.first(where: { $0.name == "code" })?.value else {
            throw Failure.authorizationExpired
        }
        let result = try await token(issuer: login.issuer, clientID: login.clientID, parameters: [
            "grant_type": "authorization_code", "code": code, "redirect_uri": redirectURI,
            "code_verifier": login.verifier
        ])
        try save(result)
        return true
    }

    static func openConnection() async throws -> Connection {
        guard var authorization = credentials() else { throw Failure.authorizationExpired }
        if authorization.expires <= Date().addingTimeInterval(60) {
            authorization = try await token(issuer: authorization.issuer, clientID: authorization.clientID, parameters: [
                "grant_type": "refresh_token", "refresh_token": authorization.refreshToken
            ], previousRefreshToken: authorization.refreshToken)
            try save(authorization)
        }
        let mcp = authorization.issuer.appending(path: "mcp")
        var headers = ["Authorization": "Bearer \(authorization.accessToken)", "Accept": "application/json, text/event-stream"]
        let (server, initialResponse) = try await json(mcp, body: [
            "jsonrpc": "2.0", "id": 1, "method": "initialize", "params": [
                "protocolVersion": "2025-06-18", "capabilities": [String: String](),
                "clientInfo": ["name": "VitaDay", "version": (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.17"]
            ]
        ], headers: headers)
        guard let info = server["result"] as? [String: Any] else { throw Failure.invalidReply }
        if let protocolVersion = info["protocolVersion"] as? String { headers["MCP-Protocol-Version"] = protocolVersion }
        if let id = initialResponse.value(forHTTPHeaderField: "Mcp-Session-Id") {
            headers["Mcp-Session-Id"] = id
            let (_, initialized) = try await request(mcp, method: "POST",
                body: try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "method": "notifications/initialized"]),
                contentType: "application/json", headers: headers)
            guard (200...299).contains(initialized.statusCode) else { throw Failure.service(initialized.statusCode) }
        }
        return Connection(url: mcp, headers: headers)
    }

    static func importLatest(using connection: Connection, activitySyncThrough: String?,
                             sleepSyncThrough: String?, today: Date = Date()) async throws -> Import {
        let calendar = Calendar(identifier: .gregorian)
        guard let monday = Plan.weekDates(containing: today).first,
              let future = calendar.date(byAdding: .day, value: 6, to: today),
              let activityDates = COROSTraining.recentSyncRange(through: today, syncedThrough: activitySyncThrough),
              let sleepDates = COROSTraining.recentSyncRange(through: today, syncedThrough: sleepSyncThrough)
        else { throw Failure.invalidReply }
        let scheduleDates = Plan.key(monday)...Plan.key(future)
        async let schedule = importSchedule(in: scheduleDates, using: connection)
        async let activities: [COROSWorkout]? = fetchLatest(
            in: activityDates, using: connection, load: importActivityBatch(in:using:)
        )
        async let sleep: [COROSSleep]? = fetchLatest(
            in: sleepDates, using: connection, load: importSleepBatch(in:using:)
        )
        return try await Import(dates: scheduleDates, activityDates: activityDates,
                                sleepDates: sleepDates, schedule: schedule, activities: activities, sleep: sleep)
    }

    private static func importSchedule(in dates: ClosedRange<String>, using connection: Connection) async throws -> [COROSWorkout]? {
        guard var entries = try await fetch("queryTrainingSchedule", using: connection, arguments: [
            "startDate": apiDate(dates.lowerBound), "endDate": apiDate(dates.upperBound)
        ], parse: COROSResponses.schedule) else { return nil }

        var sportsByPlan: [String: [COROSResponses.PlanCourseKey: WorkoutSport]] = [:]
        for index in entries.indices where entries[index].workout.scheduleSport == nil {
            try Task.checkCancellation()
            let entry = entries[index]
            if let planID = entry.planID {
                if sportsByPlan[planID] == nil {
                    sportsByPlan[planID] = try await fetch("queryTrainingPlanDetails", using: connection, arguments: [
                        "planId": planID, "startDay": apiDate(dates.lowerBound), "endDay": apiDate(dates.upperBound)
                    ], parse: COROSResponses.planCourseSports) ?? [:]
                }
                let key = COROSResponses.PlanCourseKey(date: entry.workout.date, name: entry.workout.name)
                entries[index].workout.scheduleSport = sportsByPlan[planID]?[key]
            } else if let scheduledID = entry.scheduledID {
                let sport = try await fetch("queryScheduledWorkoutDetails", using: connection, arguments: [
                    "date": apiDate(entry.workout.date), "idInPlan": scheduledID
                ], parse: COROSResponses.scheduledCourseSport)
                entries[index].workout.scheduleSport = sport ?? nil
            }
        }
        return entries.map(\.workout)
    }

    static func importActivityBatch(in range: ClosedRange<String>, using connection: Connection) async throws -> DateBatch<COROSWorkout> {
        try Task.checkCancellation()
        let limit = 50
        let page: COROSResponses.ActivityPage
        do {
            let result = try await call("querySportRecords", using: connection, arguments: [
                "startDate": apiDate(range.lowerBound), "endDate": apiDate(range.upperBound), "limit": limit
            ])
            page = try COROSResponses.activityPage(result)
        } catch let error as URLError where error.code == .timedOut {
            guard let split = COROSTraining.splitDateRange(range) else { throw error }
            return try await importActivityBatch(in: split.newer, using: connection)
        }
        guard page.activities.allSatisfy({ range.contains($0.date) }) else { throw Failure.invalidReply }
        if page.activities.count < limit && !page.hasMore {
            return DateBatch(dates: range, records: page.activities)
        }
        guard let split = COROSTraining.splitDateRange(range) else {
            throw Failure.activityLimitReached(range.lowerBound)
        }
        // Return a complete suffix first so its dates can be saved before the next request.
        return try await importActivityBatch(in: split.newer, using: connection)
    }

    static func importSleepBatch(in range: ClosedRange<String>, using connection: Connection) async throws -> DateBatch<COROSSleep> {
        try Task.checkCancellation()
        let calendar = Calendar(identifier: .gregorian)
        guard let end = Plan.date(forKey: range.upperBound),
              let earliest = calendar.date(byAdding: .day, value: 1 - COROSTraining.sleepBatchDays, to: end)
        else { throw Failure.invalidReply }
        let dates = max(range.lowerBound, Plan.key(earliest))...range.upperBound
        do {
            let text = try await call("querySleepOverview", using: connection, arguments: [
                "startDate": apiDate(dates.lowerBound), "endDate": apiDate(dates.upperBound)
            ])
            let nights = try COROSResponses.sleep(text)
            guard nights.allSatisfy({ dates.contains($0.date) && $0.isValid }) else { throw Failure.invalidReply }
            return DateBatch(dates: dates, records: nights)
        } catch let error as URLError where error.code == .timedOut {
            guard let split = COROSTraining.splitDateRange(dates) else { throw error }
            return try await importSleepBatch(in: split.newer, using: connection)
        }
    }

    private static func fetchLatest<Record>(in range: ClosedRange<String>, using connection: Connection,
                                            load: (ClosedRange<String>, Connection) async throws -> DateBatch<Record>) async throws -> [Record]? {
        do {
            let calendar = Calendar(identifier: .gregorian)
            var end = range.upperBound
            var records: [Record] = []
            while true {
                let batch = try await load(range.lowerBound...end, connection)
                records.append(contentsOf: batch.records)
                if batch.dates.lowerBound == range.lowerBound { return records }
                guard let start = Plan.date(forKey: batch.dates.lowerBound),
                      let previous = calendar.date(byAdding: .day, value: -1, to: start) else { throw Failure.invalidReply }
                end = Plan.key(previous)
            }
        } catch Failure.authorizationExpired {
            throw Failure.authorizationExpired
        } catch {
            return nil
        }
    }

    static func disconnect() throws {
        let status = SecItemDelete(keychainQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure.keychain }
    }

    private static func token(issuer: URL, clientID: String, parameters: [String: String],
                              previousRefreshToken: String? = nil) async throws -> Credentials {
        var form = parameters
        form["client_id"] = clientID
        let (data, response) = try await request(issuer.appending(path: "oauth2/token"), method: "POST",
            body: Data(encodeParameters(form).utf8), contentType: "application/x-www-form-urlencoded")
        if [400, 401].contains(response.statusCode) { throw Failure.authorizationExpired }
        let object = try decode(data, response: response)
        guard let access = object["access_token"] as? String, !access.isEmpty,
              let refresh = object["refresh_token"] as? String ?? previousRefreshToken, !refresh.isEmpty else {
            throw Failure.invalidReply
        }
        let lifetime = object["expires_in"] as? TimeInterval ?? 3_600
        return Credentials(issuer: issuer, clientID: clientID, accessToken: access, refreshToken: refresh,
                           expires: Date().addingTimeInterval(lifetime))
    }

    private static func fetch<Value>(_ name: String, using connection: Connection,
                                     arguments: [String: Any], parse: (String) throws -> Value) async throws -> Value? {
        do {
            let text = try await call(name, using: connection, arguments: arguments)
            return try parse(text)
        } catch Failure.authorizationExpired {
            throw Failure.authorizationExpired
        } catch {
            return nil
        }
    }

    private static func call(_ name: String, using connection: Connection, arguments: [String: Any]) async throws -> String {
        let (reply, _) = try await json(connection.url, body: [
            "jsonrpc": "2.0", "method": "tools/call", "id": UUID().uuidString,
            "params": ["name": name, "arguments": arguments]
        ], headers: connection.headers)
        guard let result = reply["result"] as? [String: Any], result["isError"] as? Bool != true,
              let content = result["content"] as? [[String: Any]] else { throw Failure.invalidReply }
        let text = content.compactMap { $0["text"] as? String }.map(COROSHealth.unwrapped).joined(separator: "\n")
        guard !text.isEmpty else { throw Failure.invalidReply }
        return text
    }

    private static func json(_ url: URL, method: String = "GET", body: [String: Any]? = nil,
                             headers: [String: String] = [:]) async throws -> ([String: Any], HTTPURLResponse) {
        let bytes = try body.map { try JSONSerialization.data(withJSONObject: $0) }
        let (data, response) = try await request(url, method: body == nil ? method : "POST", body: bytes,
                                                 contentType: "application/json", headers: headers)
        return (try decode(data, response: response), response)
    }

    private static func request(_ url: URL, method: String = "GET", body: Data? = nil,
                                contentType: String = "application/json",
                                headers: [String: String] = [:]) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url, timeoutInterval: 25)
        request.httpMethod = method
        request.httpBody = body
        if body != nil { request.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        let (data, result) = try await session.data(for: request)
        guard let response = result as? HTTPURLResponse else { throw Failure.invalidReply }
        return (data, response)
    }

    private static func decode(_ data: Data, response: HTTPURLResponse) throws -> [String: Any] {
        if response.statusCode == 401 { throw Failure.authorizationExpired }
        guard (200...299).contains(response.statusCode) else { throw Failure.service(response.statusCode) }
        if response.mimeType == "text/event-stream" {
            let events = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\r\n", with: "\n")
            for event in events.components(separatedBy: "\n\n").reversed() {
                let payload = event.split(separator: "\n").filter { $0.hasPrefix("data:") }
                    .map { $0.dropFirst(5).trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
                if let object = (try? JSONSerialization.jsonObject(with: Data(payload.utf8))) as? [String: Any],
                   object["id"] != nil { return object }
            }
            throw Failure.invalidReply
        }
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw Failure.invalidReply
        }
        return object
    }

    private static func trustedIssuer(_ url: URL) -> Bool {
        url.scheme == "https" && url.user == nil && url.password == nil && url.port == nil &&
        (url.path.isEmpty || url.path == "/") && url.query == nil && url.fragment == nil &&
        supportedHosts.contains(url.host ?? "")
    }

    private static func apiDate(_ key: String) -> String { key.replacingOccurrences(of: "-", with: "") }

    private static func randomValue() throws -> String {
        var bytes = Data(count: 32)
        let status = bytes.withUnsafeMutableBytes {
            SecRandomCopyBytes(kSecRandomDefault, $0.count, $0.baseAddress!)
        }
        guard status == errSecSuccess else { throw Failure.keychain }
        return base64URL(bytes)
    }

    private static func base64URL(_ bytes: Data) -> String {
        bytes.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    private static func withQuery(_ url: URL, _ parameters: [String: String]) -> URL {
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        components.percentEncodedQuery = encodeParameters(parameters)
        return components.url!
    }

    private static func encodeParameters(_ parameters: [String: String]) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return parameters.sorted { $0.key < $1.key }.map {
            "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")"
        }.joined(separator: "&")
    }

    private static var keychainQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "VitaDay.COROS",
         kSecAttrAccount as String: "OAuth"]
    }

    private static func credentials() -> Credentials? {
        var query = keychainQuery
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data,
              let saved = try? JSONDecoder().decode(Credentials.self, from: data), trustedIssuer(saved.issuer) else { return nil }
        return saved
    }

    private static func save(_ credentials: Credentials) throws {
        let attributes: [String: Any] = [
            kSecValueData as String: try JSONEncoder().encode(credentials),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemUpdate(keychainQuery as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let query = keychainQuery.merging(attributes) { _, value in value }
            guard SecItemAdd(query as CFDictionary, nil) == errSecSuccess else { throw Failure.keychain }
        } else if status != errSecSuccess {
            throw Failure.keychain
        }
    }
}

extension COROSClient {
    static func health(using connection: Connection, initial: Bool) async throws -> (COROSHealth, [String]) {
        let now = Date()
        let days = initial ? 30 : 7
        var result = COROSHealth()
        var missing: [String] = []
        for source in COROSHealth.Source.allCases {
            try Task.checkCancellation()
            let name: String
            let args: [String: Any]
            switch source {
            case .hrv: name = "querySleepHrv"; args = ["days": 7]
            case .daily: name = "queryDailyHealthData"; args = ["metrics": "all", "days": days]
            case .weight: name = "queryDailyHealthData"; args = ["metrics": "weight", "days": 366]
            case .load: name = "queryEvoLab"; args = ["section": "trainingLoad", "days": days]
            case .history: name = "queryEvoLab"; args = ["section": "recovery", "days": days]
            case .fitness: name = "queryEvoLab"; args = ["section": "overview"]
            case .recovery: name = "queryEvoLab"; args = ["section": "recovery"]
            }
            if let batch = try await fetch(name, using: connection, arguments: args, parse: { text -> COROSHealth in
                guard let parsed = COROSHealth.parse(text, source: source, now: now) else { throw Failure.invalidReply }
                return parsed
            }) {
                result.merge(batch)
            } else { missing.append(source.rawValue) }
        }
        if initial {
            for offset in [7, 14, 21, 28] {
                try Task.checkCancellation()
                let calendar = Calendar(identifier: .gregorian)
                guard let end = calendar.date(byAdding: .day, value: -offset, to: now),
                      let start = calendar.date(byAdding: .day, value: -min(6, 29 - offset), to: end) else { continue }
                let args = ["startDate": apiDate(Plan.key(start)), "endDate": apiDate(Plan.key(end))]
                if var batch = try await fetch("querySleepHrv", using: connection, arguments: args, parse: { text -> COROSHealth in
                    guard let parsed = COROSHealth.parse(text, source: .hrv, now: now) else { throw Failure.invalidReply }
                    return parsed
                }) {
                    batch.updated = [:]
                    result.merge(batch)
                } else if !missing.contains("歷史 HRV") { missing.append("歷史 HRV") }
            }
        }
        return (result, missing)
    }

    // Read only a bounded week of summaries. No export, GPS or write tools.
    static func coachWeek() async throws -> [String:String] {
        let now = Date(), cal = Calendar(identifier:.gregorian)
        guard let from = cal.date(byAdding:.day,value:-6,to:now) else { throw Failure.invalidReply }
        let dates = ["startDate":apiDate(Plan.key(from)),"endDate":apiDate(Plan.key(now))]
        let connection = try await openConnection()
        var result = [String:String]()
        for (key, name) in [("acts","querySportRecords"),("sleep","querySleepOverview"),("rec","queryEvoLab"),("hrv","querySleepHrv")] {
            var args: [String:Any] = dates
            if key == "rec" { args = ["section":"recovery","days":7] }
            if key == "acts" { args["limit"] = 50 }
            if key == "hrv" { args = ["days":7] }
            result[key] = try? await call(name,using:connection,arguments:args)
        }
        return result
    }

    static func report(_ query: COROSReport) async throws -> String {
        let connection = try await openConnection()
        return try await call(query.method, using: connection, arguments: query.arguments)
    }
}
