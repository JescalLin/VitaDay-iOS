import Foundation

struct Operation66: Codable, Identifiable, Equatable {
    static let duration = 66
    static let defaults = [
        "起床後喝一杯水", "起床後 1 小時不滑手機", "運動 45 分鐘或按課表休息",
        "閱讀 10 頁", "寫下今天的心得", "睡前 1 小時不滑手機"
    ]

    let id: UUID
    let start: String
    let tasks: [String]
    // Missing for older rounds. Generated rounds keep the same stable slot indices.
    private(set) var voyage: Voyage66?
    private(set) var exchanges: [Int: Int]?
    private(set) var reflections: [Int: String]?
    // Task positions are stable throughout each round. Days are numbered 1...66.
    private(set) var checks: [Int: Set<Int>] = [:]

    init(start: Date, tasks: [String]) {
        id = UUID()
        self.start = Plan.key(start)
        self.tasks = tasks.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    var isValid: Bool {
        guard Plan.isDateKey(start), (1...12).contains(tasks.count),
              Set(tasks).count == tasks.count,
              tasks.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.count <= 60 })
        else { return false }
        if let voyage, tasks != voyage.slots { return false }
        if let exchanges {
            guard voyage != nil, exchanges.allSatisfy({ (0..<(66 * tasks.count)).contains($0.key) && (1...10).contains($0.value) }) else { return false }
        }
        if let reflections, !reflections.allSatisfy({ (1...66).contains($0.key) && $0.value.count <= 280 }) { return false }
        return checks.allSatisfy { day, values in
            (1...Self.duration).contains(day) && !values.isEmpty && values.isSubset(of: tasks.indices)
        }
    }

    func day(on date: Date) -> Int {
        guard let first = Plan.date(forKey: start) else { return 0 }
        let calendar = Calendar(identifier: .gregorian)
        return (calendar.dateComponents([.day], from: calendar.startOfDay(for: first),
                                         to: calendar.startOfDay(for: date)).day ?? -1) + 1
    }

    func date(for day: Int) -> Date? {
        guard let first = Plan.date(forKey: start) else { return nil }
        return Calendar(identifier: .gregorian).date(byAdding: .day, value: day - 1, to: first)
    }

    mutating func toggle(_ index: Int, day: Int, now: Date = Date()) {
        guard tasks.indices.contains(index), (1...Self.duration).contains(day),
              canLog(day, now: now) else { return }
        if !checks[day, default: []].insert(index).inserted {
            checks[day]?.remove(index)
            if checks[day]?.isEmpty == true { checks.removeValue(forKey: day) }
        }
    }

    func complete(_ day: Int) -> Bool { checks[day]?.count == tasks.count }

    func stats(through today: Int) -> (total: Int, streak: Int, best: Int) {
        var total = 0, streak = 0, best = 0
        for day in 1...Self.duration where day <= today {
            if complete(day) {
                total += 1
                streak += 1
                best = max(best, streak)
            } else if day < today {
                streak = 0
            }
        }
        return (total, streak, best)
    }
}

struct Voyage66: Codable, Equatable {
    enum Aim: String, CaseIterable, Codable {
        case balance = "讓生活回到正軌", focus = "找回專注力", running = "跑得更有節奏", rest = "讓大腦下班"
        var icon: String {
            switch self {
            case .balance: "sun.max.fill"
            case .focus: "scope"
            case .running: "figure.run"
            case .rest: "moon.stars.fill"
            }
        }
        var route: [Int] {
            switch self {
            case .balance: [0,1,2,3,4,5]
            case .focus: [1,1,4,1,2,1]
            case .running: [3,3,0,3,2,3]
            case .rest: [2,2,5,2,0,2]
            }
        }
    }
    enum Block: String, CaseIterable, Codable {
        case delay = "總是拖到明天", phone = "一滑就停不下來", tired = "下班後沒力氣"
        var tip: String {
            switch self {
            case .delay: "先清一小塊空間，讓第一步小到不用考慮。"
            case .phone: "先替手機找個停車位，把空下來的時間留給自己。"
            case .tired: "把需要動腦的事留在白天，晚上只做輕鬆的收尾。"
            }
        }
    }
    enum Pace: String, CaseIterable, Codable {
        case soft = "輕量", normal = "日常", hard = "硬派"
        var count: Int { self == .soft ? 2 : (self == .normal ? 3 : 4) }
        var rule: String {
            switch self {
            case .soft: "2 個任務，每項 1 分鐘，適合忙碌日"
            case .normal: "3 個任務，每項 1–3 分鐘，可換任務、補登"
            case .hard: "4 個任務，每項 2–5 分鐘，限當天完成，不換題"
            }
        }
    }
    var aim: Aim = .balance
    var block: Block = .delay
    var pace: Pace = .normal
    var slots: [String] { Array(["主線","突破","探索","加碼"].prefix(pace.count)) }
    static let realms = ["晨光港","碧潮灣","雲杉谷","流火嶺","星霜湖","極光島"]
    static let symbols = ["sunrise.fill","water.waves","leaf.fill","flame.fill","snowflake","sparkles"]
    static let topics = ["啟動","專注","放鬆","跑者","學習","連結","離線","整理","充電"]
    static let icons = ["sun.max.fill","scope","wind","figure.run","book.fill","heart.fill","iphone.slash","square.grid.2x2.fill","cup.and.saucer.fill"]
    static let cues = [
        "選一個順手的時機，讓它接在每天都做的事後面。",
        "只留一個畫面。想到別的事就先記下，等結束再處理。",
        "找到舒服的姿勢，讓呼吸自然來去，不用刻意控制速度。",
        "照自己的課表和身體感受做，休息日不必加練。",
        "看完先把書闔起來，試著用自己的話重說一次。",
        "選一個真實的小細節，比寫得漂亮更有意思。",
        "把手機放到伸手拿不到的位置，再開始計時。",
        "先定一個很小的範圍。時間到就可以停手。",
        "留一點完全沒有產出要求的時間給自己。"
    ]
    // Frozen first edition. Each track visits all eleven prompts before repeating.
    static let prompts: [[String]] = [
        ["走到窗邊，找三種顏色","換個地方喝第一口水","出門前看一眼天空","整理今天要帶的包","把書放在早餐旁","聽一段平常忽略的聲音","走一小段不同的路","把鑰匙放在固定的位置","寫下今天最期待的事","替明天留一個小驚喜","選一件想保留的晨間習慣"],
        ["關掉雜頁，只做最重要的一步","把待辦改成一句動詞開頭的話","替卡住的問題畫一張草圖","寫下三件今天可以先不做的事","用紙筆拆出下一步","把一件小事做到可以交出去","只讀一段，不切換視窗","替常被打斷的工作設一道界線","把一個難題講給自己聽","整理一條可重複使用的流程","回想今天最專心的時刻"],
        ["鬆開肩膀，安靜聽呼吸","記下腦中反覆出現的一句話","關掉背景聲，留一段安靜","替明天的自己寫一張便條","坐到窗邊慢慢看遠方","留意腳底接觸地面的感覺","把今天沒做完的事排到明天","找一個最舒服的角落靜坐","把一件擔心的事寫在紙上","調暗燈光，替今天收尾","列出這週讓你放鬆的三件事"],
        ["看今天的課表，選出最重要的一件事","檢查跑鞋與鞋帶","替下次出門安排一條短路線","記下上次跑步最舒服的一段","整理下次訓練要穿的衣服","翻一筆跑步紀錄，找出配速變化","想像下一次起跑的前幾步","檢查耳機和手錶電量","寫下今天雙腿的感覺","找一個沿途可以折返的地標","替這週的自己寫一句賽後評語"],
        ["翻開手邊的書，讀完一小段","抄一句今天用得上的話","挑一個陌生的詞查意思","寫下一個想弄懂的問題","用一句話解釋昨天學到的事","找出一個跟你想法相反的觀點","把一個概念畫成三個方框","重讀以前畫線的一段文字","拿生活中的小事舉一個例子","把筆記縮成十個字","選一個想在明天試用的觀念"],
        ["寫下今天想感謝的人","傳一句具體的鼓勵","回想一場讓你笑出來的對話","替家人做好一件順手的小事","聽身邊的人把一句話講完","想一個值得約朋友去的地方","寫一句想對過去的自己說的話","挑一張照片，記下背後的故事","把一句抱怨改成清楚的請求","稱讚自己今天做對的一件事","想一想誰讓這週輕鬆了一點"],
        ["把手機翻面，專心享受手邊的飲品","關掉一個不必要的通知","把最常滑的 App 移出首頁","讓餐桌暫時沒有螢幕","排隊時看四周，不拿手機","把充電線移到床邊以外","刪掉一張多餘的截圖","整理一頁主畫面","拿起手機前先說出目的","關掉自動播放或靜音一個頻道","看看今天最常開的 App"],
        ["清出桌上一個手掌大的空位","把一件物品送回原位","打開拖最久的檔案，動手改一行","把第一步縮到現在就做得完","準備好明天第一件事的工具","丟掉或回收一件用不到的東西","把卡住的事拆成三小步","把下載資料夾裡一個檔案歸位","完成一個一直忘記的小動作","替明天留一張開工提示","找出這週最有效的開始方式"],
        ["找個有靠背的地方放空","播放一段喜歡的音樂","看著天空讓念頭自己飄走","替自己留一段不用回訊息的時間","找一種喜歡的氣味","換上讓身體自在的衣服","把手邊的工作完整收起來","洗把臉，慢慢擦乾","找出今天最想記住的畫面","拿張紙隨手塗鴉","把明天的一件小事交給明天"]
    ]
    func mission(day: Int, slot: Int, shift: Int) -> Mission66 {
        let chapter = (day-1)/11
        let index = (day-1)%11
        let lead = aim.route[chapter]
        let side = block == .phone ? 6 : (block == .delay ? 7 : 8)
        let other = (lead + 1 + (day+chapter)%5)%6
        let extra = (other + 1)%6 == lead ? (other + 2)%6 : (other + 1)%6
        let track = [lead,side,other,extra][slot]
        let offset = (index + chapter*(3+slot) + slot*2 + shift)%11
        let minutes = pace == .soft ? 1 : (pace == .hard ? 2 + min(3,chapter/2 + (slot == 0 ? 1 : 0)) : 1 + (slot == 0 ? chapter/2 : 0))
        return Mission66(title: Self.prompts[track][offset], topic: Self.topics[track], icon: Self.icons[track], hint: Self.cues[track], minutes: minutes)
    }
}

struct Mission66: Equatable {
    let title: String
    let topic: String
    let icon: String
    let hint: String
    let minutes: Int
}

extension Operation66 {
    init(start: Date, voyage: Voyage66) {
        self.init(start: start, tasks: voyage.slots)
        self.voyage = voyage
    }
    func canLog(_ day: Int, now: Date = Date()) -> Bool {
        let today = self.day(on: now)
        return (1...66).contains(day) && day <= today && (voyage?.pace != .hard || day == today)
    }
    func mission(_ day: Int, _ index: Int) -> Mission66 {
        guard let voyage, (1...66).contains(day) else {
            return Mission66(title: tasks[index], topic: "原有任務", icon: "flag.fill", hint: "完成後回來打卡。", minutes: 1)
        }
        let shift = exchanges?[(day-1)*tasks.count + index] ?? 0
        return voyage.mission(day: day, slot: index, shift: shift)
    }
    mutating func exchange(_ day: Int, _ index: Int, now: Date = Date()) {
        guard let voyage, voyage.pace != .hard, day == self.day(on: now), canLog(day, now: now),
              tasks.indices.contains(index), checks[day]?.contains(index) != true else { return }
        let key = (day-1)*tasks.count + index
        var changes = exchanges ?? [:]
        if changes[key] == 10 { changes.removeValue(forKey: key) }
        else { changes[key, default: 0] += 1 }
        exchanges = changes.isEmpty ? nil : changes
    }
    mutating func reflect(_ text: String, day: Int, now: Date = Date()) {
        guard (1...66).contains(day), day <= self.day(on: now) else { return }
        var notes = reflections ?? [:]
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { notes.removeValue(forKey: day) }
        else { notes[day] = String(trimmed.prefix(280)) }
        reflections = notes.isEmpty ? nil : notes
    }
    var taskXP: Int { voyage?.pace == .hard ? 15 : 10 }
    func xp(through today: Int) -> Int {
        // Derive all rewards from the log, so undo, backfill and widget taps stay idempotent.
        var points = 0, chain = 0
        for day in 1...66 where day <= today {
            points += (checks[day]?.count ?? 0) * taskXP
            if complete(day) {
                chain += 1
                points += 20 + (chain % 7 == 0 ? 50 : 0) + (day % 11 == 0 ? 30 : 0)
            } else { chain = 0 }
        }
        return points
    }
}

