import SwiftUI
import WebKit
import WidgetKit
import UniformTypeIdentifiers
import ImageIO
import MapKit
import AVFoundation

// An isolated GET session without credentials. Only validated images or FIT data can be returned.
private final class MediaLoader: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil) // Check each redirect before following it.
    }

    static func load(_ address: String, fit: Bool = false) async throws -> String {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 18
        let session = URLSession(configuration: config, delegate: MediaLoader(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var target = URL(string: address)
        let limit = 8 * 1024 * 1024
        for _ in 0...3 {
            guard let url = target, url.scheme?.lowercased() == "https",
                  url.user == nil, url.password == nil, (url.port ?? 443) == 443,
                  let host = url.host?.lowercased(), host.contains("."), !host.hasSuffix(".local"),
                  !host.hasSuffix(".localhost"), host.last?.isLetter == true,
                  !host.contains(":") else { throw URLError(.badURL) }
            var req = URLRequest(url: url)
            req.setValue(fit ? "*/*" : "image/*", forHTTPHeaderField: "Accept")
            let (bytes, response) = try await session.bytes(for: req)
            guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            if [301,302,303,307,308].contains(http.statusCode),
               let location = http.value(forHTTPHeaderField: "Location") {
                target = URL(string: location, relativeTo: url)?.absoluteURL
                continue
            }
            guard http.statusCode == 200, http.expectedContentLength <= Int64(limit) else {
                throw URLError(.badServerResponse)
            }
            var data = Data()
            for try await byte in bytes {
                guard data.count < limit else { throw URLError(.dataLengthExceedsMaximum) }
                data.append(byte)
            }
            if fit {
                guard data.count > 12, data[8..<12].elementsEqual(".FIT".utf8) || data.starts(with:[80,75,3,4]) else {
                    throw URLError(.cannotDecodeContentData)
                }
                return data.base64EncodedString()
            }
            let options: [CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,
                kCGImageSourceCreateThumbnailWithTransform:true, kCGImageSourceThumbnailMaxPixelSize:640]
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let attrs = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString:Any],
                  let width = attrs[kCGImagePropertyPixelWidth] as? Int,
                  let height = attrs[kCGImagePropertyPixelHeight] as? Int,
                  width > 0, height > 0, width <= 50000000 / height,
                  let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
                  let png = UIImage(cgImage:thumb).pngData() else { throw URLError(.cannotDecodeContentData) }
            return "data:image/png;base64," + png.base64EncodedString()
        }
        throw URLError(.httpTooManyRedirects)
    }
}

@MainActor final class MobileBridge: NSObject, ObservableObject, WKScriptMessageHandler, WKNavigationDelegate {
    @Published var panel: String?
    @Published var exporting = false
    @Published var importing = false
    var exportData = Data()
    var mode = ""
    var snapshot: () -> [String:Any] = { [:] }
    weak var browser: WKWebView?
    weak var store: Store?
    // AVAudioPlayer owns the hardware-clocked loop even when WebKit is suspended.
    private var beatPlayer: AVAudioPlayer?
    private var beatRate = 0
    private var observingBeat = false
    private var currentBeat: Int { beatPlayer?.isPlaying == true ? beatRate : 0 }
    private func stopBeat() {
        beatPlayer?.stop()
        if beatPlayer != nil {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        beatPlayer = nil
        beatRate = 0
    }
    @objc nonisolated private func beatInterrupted(_ note: Notification) {
        if note.name == AVAudioSession.routeChangeNotification {
            guard let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
        } else if note.name == AVAudioSession.interruptionNotification {
            guard let kind = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  kind == AVAudioSession.InterruptionType.began.rawValue else { return }
        }
        // Audio route notifications can arrive on a secondary thread.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.beatPlayer != nil else { return }
            self.stopBeat()
            self.script("cadenceState",[0])
        }
    }
    private func setBeat(_ message: [String:Any]) throws {
        guard let spm = message["spm"] as? Int else { throw URLError(.badServerResponse) }
        if spm == 0 { stopBeat(); return }
        guard (60...240).contains(spm), let raw = message["wave"] as? String,
              raw.count < 260000, let data = Data(base64Encoded:raw),
              data.count == 44 + 2 * Int((5760000.0 / Double(spm)).rounded()) else {
            throw URLError(.cannotDecodeContentData)
        }
        if !observingBeat {
            observingBeat = true
            for event in [AVAudioSession.interruptionNotification, AVAudioSession.routeChangeNotification,
                          AVAudioSession.mediaServicesWereResetNotification] {
                NotificationCenter.default.addObserver(self,selector:#selector(beatInterrupted(_:)),name:event,object:nil)
            }
        }
        let next = try AVAudioPlayer(data:data)
        next.numberOfLoops = -1
        let audio = AVAudioSession.sharedInstance()
        try audio.setCategory(.playback,mode:.default,options:[.mixWithOthers])
        try audio.setActive(true)
        beatPlayer?.stop()
        beatPlayer = next
        guard next.prepareToPlay(), next.play() else { throw URLError(.cannotOpenFile) }
        beatRate = spm
    }
    private var pendingWater = false
    private var pendingBoost = false
    var routePoints = [CLLocationCoordinate2D]()
    var ready = false
    var source = "COROS"
    var prefs = [String:Bool]()
    private let filename = URL.applicationSupportDirectory.appending(path:"VitaDay-Mobile-v1.json")
    private func script(_ function: String, _ args: [Any]) {
        guard let body = try? JSONSerialization.data(withJSONObject:args) else { return }
        browser?.evaluateJavaScript(function+"(..."+String(decoding:body,as:UTF8.self)+")")
    }
    func reload() { if ready { script("refresh",[snapshot()]) } }
    func imported(_ result: Result<URL,Error>) {
        guard let url = try? result.get() else { return }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf:url, options:.mappedIfSafe), data.count <= 25_000_000,
              let text = String(data:data,encoding:.utf8) else { script("toast",["檔案過大或無法讀取"]); return }
        script("fromFile",[mode,text])
    }
    func open(_ route: RitualDestination) {
        switch route {
        case .water:
            if !ready { pendingWater = true }
            else if prefs["water"] != false { script("go",["water"]) }
        case .races: panel = "race"
        case .challenge:
            if !ready { pendingBoost = true }
            else if prefs["boost"] != false { script("go",["boost"]) }
        case .health: if ready { script("go",["record"]) }
        case .mileage: if ready { script("go",["record"]) }
        case .today: if ready { script("go",["home"]) }
        }
    }
    private func update(_ state: [String:Any]) {
        source = state["brand"] as? String ?? "COROS"
        UserDefaults.standard.set(source,forKey:"watch.brand")
        prefs = state["features"] as? [String:Bool] ?? [:]
        for (name,flag) in prefs { UserDefaults.standard.set(flag,forKey:"feature."+name) }
    }
    // The preview loads the YouTube API separately. It cannot receive device data or call VitaDay.
    private var preview: WKWebView?
    private var previewKey = ""
    private func dismissPreview() {
        preview?.stopLoading()
        preview?.removeFromSuperview()
        preview = nil
        previewKey = ""
    }
    private func readList(_ list: String, key: String) {
        dismissPreview()
        guard let browser, list.range(of:"^[a-zA-Z0-9_-]{12,110}$",options:.regularExpression) != nil,
              let url = Bundle.main.url(forResource:"Playlist",withExtension:"html"),
              let html = try? String(contentsOf:url,encoding:.utf8) else {
            script("response",[key,"","無法開啟預覽"]); return
        }
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.websiteDataStore = .nonPersistent()
        let width = min(480,max(215,browser.bounds.width-64))
        let height = max(202,width*9/16)
        let box = WKWebView(frame:CGRect(x:(browser.bounds.width-width)/2,y:(browser.bounds.height-height)/2,width:width,height:height),configuration:cfg)
        box.autoresizingMask = [.flexibleLeftMargin,.flexibleRightMargin,.flexibleTopMargin,.flexibleBottomMargin]
        box.layer.cornerRadius = 12
        box.clipsToBounds = true
        preview = box
        previewKey = key
        browser.addSubview(box)
        box.loadHTMLString(html.replacingOccurrences(of:"__VITA_LIST__",with:list),baseURL:URL(string:"https://com.dailyritual.personal/"))
        Task { [weak self, weak box] in
            for _ in 0..<36 {
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard let self, let box, self.preview === box else { return }
                if let result = try? await box.evaluateJavaScript("readPlaylist()") as? String,
                   !result.isEmpty, result.count < 120000 {
                    self.dismissPreview()
                    self.script("response",[key,result]); return
                }
            }
            guard let self, self.previewKey == key else { return }
            self.dismissPreview()
            self.script("response",[key,"","未取得播放清單"])
        }
    }
    func userContentController(_ userContentController: WKUserContentController, didReceive msg: WKScriptMessage) {
        guard msg.frameInfo.isMainFrame, let text = msg.body as? String,
              let value = try? JSONSerialization.jsonObject(with:Data(text.utf8)) as? [String:Any],
              let action = value["action"] as? String else { return }
        let key = value["key"] as? String ?? ""
        switch action {
        case "beatStatus": script("cadenceState",[currentBeat])
        case "cadence":
            do {
                try setBeat(value)
                script("response",[key,currentBeat])
            } catch {
                stopBeat()
                script("response",[key,"","無法播放步頻音，請重新開始"])
            }
        case "playlist": readList(value["list"] as? String ?? "",key:key)
        case "cancelPlaylist":
            let previous = previewKey
            dismissPreview()
            if !previous.isEmpty { script("response",[previous,"","已取消"]) }
        case "ready":
            var state: [String:Any] = [:]
            if FileManager.default.fileExists(atPath:filename.path) {
                guard let data = try? Data(contentsOf:filename),
                      let old = try? JSONSerialization.jsonObject(with:data) as? [String:Any] else {
                    script("toast",["無法讀取資料，已停止寫入。"]); return
                }
                state = old
            }
            update(state)
            ready = true
            script("boot",[state,snapshot()])
            if pendingBoost { pendingBoost = false; open(.challenge) }
            if pendingWater {
                pendingWater = false
                open(.water)
            }
        case "activityHistory":
            guard ready, let store, store.corosConnected else {
                script("response",[key,"","請先連結 COROS"]); return
            }
            Task {
                await store.syncActivityHistory()
                script("response",[key,snapshot()])
            }
        case "daily66":
            guard ready, let store, prefs["boost"] != false,
                  let id = value["id"] as? String, let day = value["day"] as? Int,
                  let index = value["index"] as? Int, let title = value["title"] as? String,
                  let done = value["done"] as? Bool, let swap = value["swap"] as? Bool else {
                script("response",[key,"","請重新整理任務"]); return
            }
            let now = Date()
            let ok = store.update { plan in
                guard let i = plan.challenges.indices.last else { return }
                let round = plan.challenges[i]
                guard round.id.uuidString == id, round.day(on:now) == day,
                      round.tasks.indices.contains(index), round.canLog(day,now:now),
                      round.mission(day,index).title == title,
                      (round.checks[day]?.contains(index) == true) == done else { return }
                if swap { plan.challenges[i].exchange(day,index,now:now) }
                else { plan.challenges[i].toggle(index,day:day,now:now) }
            }
            if ok { script("response",[key,snapshot()]) }
            else { script("response",[key,"","任務未儲存"]) }
        case "drink":
            guard ready, let store, let day = value["day"] as? String,
                  let date = Plan.date(forKey:day), date <= Date() else { return }
            let id = UUID(uuidString:value["id"] as? String ?? "")
            switch value["op"] as? String {
            case "add":
                guard let id, Calendar.current.isDateInToday(date) else { reload(); return }
                if !store.update({ plan in
                    guard plan.hydration.log(presetID:id) else { throw PlanRepositoryError.changedDrink }
                }) { script("toast",["無法儲存，請確認飲品設定。"]) }
            case "remove":
                guard let id else { return }
                store.removeDrink(id:id,on:date)
                if store.plan.hydration.entries(on:date).contains(where:{ $0.id == id }) {
                    script("toast",["無法刪除飲水紀錄。"])
                }
            case "history": break
            default: return
            }
            script("receiveWater",[store.plan.hydration.mobileDay(date)])
        case "save":
            guard ready, let data = (value["text"] as? String)?.data(using:.utf8),
                  let state = try? JSONSerialization.jsonObject(with:data) as? [String:Any] else { return }
            update(state)
            do {
                try FileManager.default.createDirectory(at:filename.deletingLastPathComponent(),withIntermediateDirectories:true)
                try data.write(to:filename,options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])
            } catch { script("toast",["儲存失敗，請確認可用空間。"]) }
        case "summary": MobileSummary.write(value); WidgetCenter.shared.reloadAllTimelines()
        case "native": panel = value["name"] as? String
        case "export":
            exportData = Data((value["text"] as? String ?? "").utf8)
            exporting = true
        case "file": mode = value["mode"] as? String ?? ""; importing = true
        case "open":
            if let url = URL(string:value["url"] as? String ?? ""), url.scheme == "https",
               ["www.youtube.com","developer.garmin.com"].contains(url.host ?? "") { UIApplication.shared.open(url) }
        case "coachKey":
            do {
                if let token = value["value"] as? String {
                    guard token.isEmpty || (token.hasPrefix("sk-") && token.utf8.count <= 512 &&
                        !token.contains(where: { $0.isWhitespace || $0.isNewline })) else { throw URLError(.badURL) }
                    _ = try MobileVault.key("openai",update:token)
                }
                let present = try MobileVault.key("openai",update:nil)
                script("response",[key,present.isEmpty ? "off" : "on"])
            } catch { script("response",[key,"","無法存取教練金鑰"]) }
        case "coachAsk":
            Task {
                do {
                    let response = try await MobileTransport.askCoach(value["body"] as? String ?? "")
                    script("response",[key,response])
                } catch { script("response",[key,"","無法連線至 OpenAI"]) }
            }
        case "coachWeek":
            guard store?.corosConnected == true else { script("response",[key,"","請先連結 COROS"]); return }
            Task {
                do {
                    let week = try await COROSClient.coachWeek()
                    script("response",[key,week])
                } catch { script("response",[key,"","無法連線至 COROS"]) }
            }
        case "secret":
            guard value["name"] as? String == "garmin" else { script("response",[key,"","不支援的項目"]); return }
            do {
                let out = try MobileVault.key(value["name"] as? String ?? "", update:value["value"] as? String)
                script("response",[key,out])
            } catch { script("response",[key,"","無法存取鑰匙圈"]) }
        case "monthlyGoal":
            guard ready, let store, let amount = value["km"] as? Int, (0...4000).contains(amount),
                  store.update({ $0.monthlyGoalKM = amount == 0 ? nil : amount }) else {
                script("response",[key,"","無法儲存月目標"]); return
            }
            script("response",[key,amount])
        case "streetMap":
            guard let points = value["points"] as? [[Double]], (2...500).contains(points.count) else { return }
            let path = points.compactMap { p -> CLLocationCoordinate2D? in
                guard p.count == 2 else { return nil }
                let coord = CLLocationCoordinate2D(latitude:p[0], longitude:p[1])
                return CLLocationCoordinate2DIsValid(coord) ? coord : nil
            }
            guard path.count >= 2 else { return }
            routePoints = path
            panel = "streetMap"
        case "personalRecords", "fitLink":
            let request: COROSReport
            if action == "personalRecords" {
                request = COROSReport("跑步個人紀錄","queryPersonalRecords",["sport":"run"])
            } else {
                guard let label = value["label"] as? String, let sport = value["sport"] as? Int,
                      [100,102,103].contains(sport), !label.isEmpty, label.allSatisfy({ $0.isNumber }),
                      store?.plan.corosTraining.completed.contains(where:{ $0.id == "activity-"+label && $0.sportType == sport }) == true
                else { script("response",[key,"","無此場活動"]); return }
                request = COROSReport("單場 FIT","queryActivityFitFileDownloadUrls",["labelId":label,"sportType":sport])
            }
            Task {
                do {
                    let text = try await COROSClient.report(request)
                    script("response",[key,text])
                } catch { script("response",[key,"","無法取得 COROS 資料"]) }
            }
        case "fitData", "shoePhoto":
            let address = value["url"] as? String ?? ""
            Task {
                do {
                    let photo = try await MediaLoader.load(address, fit:action == "fitData")
                    script("response",[key,photo])
                } catch { script("response",[key,"",action == "fitData" ? "無法取得 FIT" : "無法取得跑鞋圖片"]) }
            }
        case "net":
            Task {
                do { let r = try await MobileTransport.fetch(value); script("response",[key,r]) }
                catch { script("response",[key,"","連線失敗"]) }
            }
        default: break
        }
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { ready = false; webView.reload() }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if navigationAction.targetFrame?.isMainFrame == false { decisionHandler(.allow); return }
        let url = navigationAction.request.url
        if url?.host == "vitaday.local" || url?.scheme == "about" { decisionHandler(.allow); return }
        if url?.scheme == "https", navigationAction.navigationType == .linkActivated { UIApplication.shared.open(url!) }
        decisionHandler(.cancel)
    }
}

struct MobileScreen: UIViewRepresentable {
    let bridge: MobileBridge
    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.applicationNameForUserAgent = "VitaDay/1.26 (+https://github.com/JescalLin/VitaDay-iOS)"
        cfg.allowsInlineMediaPlayback = true
        cfg.allowsPictureInPictureMediaPlayback = true
        cfg.userContentController.add(bridge,name:"vita")
        let web = WKWebView(frame:.zero,configuration:cfg)
        bridge.browser = web
        web.navigationDelegate = bridge
        web.isOpaque = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        if let url = Bundle.main.url(forResource:"Vita",withExtension:"html"),
           let html = try? String(contentsOf:url,encoding:.utf8) {
            web.loadHTMLString(html,baseURL:URL(string:"https://vitaday.local/"))
        }
        return web
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
    static func dismantleUIView(_ uiView: WKWebView, coordinator: ()) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName:"vita")
    }
}
