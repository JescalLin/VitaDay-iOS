import SwiftUI
import WebKit
import WidgetKit
import UniformTypeIdentifiers

@MainActor final class MobileBridge: NSObject, ObservableObject, WKScriptMessageHandler, WKNavigationDelegate {
    @Published var panel: String?
    @Published var exporting = false
    @Published var importing = false
    var exportData = Data()
    var mode = ""
    var snapshot: () -> [String:Any] = { [:] }
    weak var browser: WKWebView?
    weak var store: Store?
    private var pendingWater = false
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
        case .challenge: if prefs["boost"] != false { panel = "boost" }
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
            if pendingWater {
                pendingWater = false
                open(.water)
            }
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
        case "secret":
            do {
                let out = try MobileVault.key(value["name"] as? String ?? "", update:value["value"] as? String)
                script("response",[key,out])
            } catch { script("response",[key,"","無法存取鑰匙圈"]) }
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
