import SwiftUI
private let healthPhases = ["規律作息","專注呼吸","活動關節","平衡補給","深度休息","建立習慣"]

private struct Sky66: View {
    let day: Int
    var body: some View {
        ZStack(alignment:.trailing) {
            LinearGradient(colors:[.vitaInk, .vitaPine, .teal],startPoint:.topLeading,endPoint:.bottomTrailing)
            Image(systemName:["figure.run","heart.fill","figure.strengthtraining.traditional","drop.fill","bed.double.fill","medal.fill"][min(5,max(0,(day-1)/11))])
                .resizable().scaledToFit().padding(24).foregroundStyle(.mint.opacity(0.64))
        }.accessibilityHidden(true)
    }
}

private struct Banner66: View {
    let day: Int
    let title: String
    let line: String
    var body: some View {
        VStack(alignment:.leading,spacing:9) {
            Text("HEALTH BOOST   /   66").font(.caption2.bold()).tracking(1.6).foregroundStyle(Color.vitaLime)
            Text(title).font(.system(.title,design:.rounded,weight:.heavy))
            Text(line).font(.subheadline.weight(.medium)).fixedSize(horizontal:false,vertical:true)
        }
        .padding(20).padding(.trailing,100).frame(maxWidth:.infinity,minHeight:172,alignment:.leading)
        .foregroundStyle(.white)
        .background { LinearGradient(colors:[.black.opacity(0.54),.clear],startPoint:.leading,endPoint:.trailing).background(Sky66(day:day)) }
        .clipShape(RoundedRectangle(cornerRadius:26,style:.continuous))
    }
}

private extension View {
    func action66() -> some View {
        self.font(.headline).foregroundStyle(Color.vitaInk)
            .frame(maxWidth:.infinity,minHeight:52)
            .background(Color.vitaLime,in:RoundedRectangle(cornerRadius:17))
    }
}

struct ChallengeCard: View {
    @EnvironmentObject private var store: Store
    let date: Date
    var body: some View {
        let round = store.plan.challenges.last
        let day = round?.day(on:date) ?? 0
        let active = (1...66).contains(day)
        VStack(alignment:.leading,spacing:12) {
            NavigationLink {
                ChallengeView(initialDay:active && !Calendar.current.isDateInToday(date) ? day : nil)
            } label: {
                if let round, round.voyage != nil, active {
                    let xp = round.xp(through:day)
                    let count = round.checks[day]?.count ?? 0
                    Banner66(day:day,title:"升級加成",line:"第 \(day) 天   ·   Lv. \(xp/150+1)\n" + (round.complete(day) ? "今日健康卡已解鎖  ›" : "任務 \(count)/\(round.tasks.count)   ·   進入健康階段  ›"))
                } else {
                    Banner66(day:1,title:"升級加成",line: round == nil ? "每天一組新任務\n點我開始  ›" : (round?.voyage == nil ? "舊紀錄已保留\n開始健康挑戰  ›" : "回顧挑戰  ›"))
                }
            }.buttonStyle(.plain)
            if let round, active, round.voyage != nil, !round.complete(day),
               let i = round.tasks.indices.first(where: { round.checks[day]?.contains($0) != true }) {
                NavigationLink {
                    ChallengeView(initialDay:Calendar.current.isDateInToday(date) ? nil : day)
                } label: {
                    HStack {
                        VitaGlyph(symbol:round.mission(day,i).icon,tint:.ritualGreen)
                        Text(round.mission(day,i).title).font(.subheadline.bold()).multilineTextAlignment(.leading)
                        Spacer()
                        Image(systemName:"arrow.right.circle.fill").foregroundStyle(Color.ritualGreen)
                    }.padding(.horizontal,6)
                }.buttonStyle(.plain)
            }
        }
    }
}

private struct Departure66: View {
    @EnvironmentObject private var store: Store
    let previous: Operation66?
    let started: () -> Void
    @State private var profile = Voyage66()
    @State private var stage = 0
    @State private var confirm = false

    private func choice(_ title:String,_ symbol:String,_ detail:String = "",selected:Bool,action:@escaping () -> Void) -> some View {
        Button(action:action) {
            HStack(spacing:12) {
                VitaGlyph(symbol:symbol,tint:selected ? .ritualGreen : .vitaPurple)
                VStack(alignment:.leading,spacing:4) {
                    Text(title).font(.headline)
                    if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                Image(systemName:selected ? "checkmark.circle.fill" : "circle").foregroundStyle(Color.ritualGreen)
            }.multilineTextAlignment(.leading).padding(15).modifier(VitaSurface(radius:18))
        }.buttonStyle(.plain)
    }

    var body: some View {
        VStack(alignment:.leading,spacing:15) {
            Banner66(day:1,title:"六個健康階段",line:"66 天，66 張健康卡\n今天從規律作息開始")
            if stage == 0 {
                Text("先找回自己的節奏").font(.title3.bold())
                Text("每天收到一組新任務。做完一項就有 XP，全部完成就能翻開今天的健康卡。").font(.subheadline).foregroundStyle(.secondary)
                preview
                Button { launch() } label: { Label("直接開始",systemImage:"figure.run.fill").action66() }
                Button { stage = 1 } label: {
                    Text("用 3 個問題配對路線").font(.headline).frame(maxWidth:.infinity,minHeight:44)
                }
            } else {
                ProgressView(value:Double(stage),total:4).tint(Color.ritualGreen)
                Text(["","最想改變什麼？","平常最容易卡在哪裡？","每天想走多遠？","你的習慣計畫"][stage]).font(.title2.bold())
                if stage == 1 {
                    ForEach(Voyage66.Aim.allCases,id:\.self) { aim in
                        choice(aim.rawValue,aim.icon,selected:profile.aim == aim) { profile.aim = aim; stage = 2 }
                    }
                } else if stage == 2 {
                    ForEach(Voyage66.Block.allCases,id:\.self) { block in
                        choice(block.rawValue,"bolt.fill",selected:profile.block == block) { profile.block = block; stage = 3 }
                    }
                } else if stage == 3 {
                    ForEach(Voyage66.Pace.allCases,id:\.self) { pace in
                        choice(pace.rawValue,"flag.fill",pace.rule,selected:profile.pace == pace) { profile.pace = pace; stage = 4 }
                    }
                } else {
                    Text(profile.block.tip).foregroundStyle(.secondary)
                    preview
                    Button { launch() } label: { Label("開始第 1 天",systemImage:"figure.run.fill").action66() }
                }
                Button("上一步") { stage = max(0,stage - 1) }
            }
        }
        .alert("封存原有挑戰並從今天開始？",isPresented:$confirm) {
            Button("保留原狀",role:.cancel) {}
            Button("封存並開始") { start() }
        } message: { Text("原本的任務、心得和打卡都能在歷次挑戰查看。") }
    }

    private var preview: some View {
        RitualCard {
            VStack(alignment:.leading,spacing:13) {
                Text(profile.aim.rawValue + " · " + profile.pace.rawValue).font(.headline)
                Text(profile.pace.rule).font(.caption).foregroundStyle(.secondary)
                ForEach(profile.slots.indices,id:\.self) { i in
                    let m = profile.mission(day:1,slot:i,shift:0)
                    Label(m.title,systemImage:m.icon).font(.subheadline)
                }
            }
        }
    }
    private func launch() { if previous == nil { start() } else { confirm = true } }
    private func start() {
        let next = Operation66(start:Date(),voyage:profile)
        if store.update({ plan in
            guard plan.challenges.last?.id == previous?.id else { return }
            plan.challenges.append(next)
        }), store.plan.challenges.last?.id == next.id { started() }
    }
}


struct ChallengeView: View {
    @EnvironmentObject private var store: Store
    @State private var selected: Int?
    @State private var tab = 0
    @State private var setting = false
    @State private var reward: Star66?
    @State private var note: Star66?
    @State private var focus: Session66?
    @State private var feedback = 0
    @State private var deck = false

    init(initialDay: Int? = nil) { _selected = State(initialValue:initialDay) }

    var body: some View {
        TimelineView(.everyMinute) { clock in
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment:.leading,spacing:16) {
                        Color.clear.frame(height:1).id("start")
                        if let r = store.plan.challenges.last {
                            let today = r.day(on:clock.date)
                            let day = max(1,min(selected ?? today,66,today))
                            if r.voyage == nil && !deck && selected == nil {
                                Departure66(previous:r,started:reset)
                                Button("繼續原有挑戰 · 查看紀錄") { deck = true }.frame(maxWidth:.infinity,minHeight:44)
                            } else {
                                cockpit(r,day:day,today:today)
                                Picker("健康習慣",selection:$tab) {
                                    Text("任務").tag(0)
                                    Text("進度表").tag(1)
                                    Text("收藏").tag(2)
                                }.pickerStyle(.segmented)
                                switch tab {
                                case 1: atlas(r,today:today)
                                case 2: collection(r,today:today)
                                default:
                                    if today >= 1 { tasks(r,day:day,today:today).id("\(r.id)-\(day)") }
                                    else { Text("本輪從 \(Plan.displayDate(r.start)) 開始。") }
                                }
                                if today > 66 || r.complete(66) && today == 66 {
                                    RitualCard {
                                        VStack(alignment:.leading,spacing:8) {
                                            Text("健康挑戰總結").font(.title2.bold())
                                            Text("走過 6 個階段，收下 \(r.stats(through:66).total) 張健康卡。下一趟想換一個目標嗎？")
                                        }
                                    }
                                }
                                history
                                Button { setting = true } label: {
                                    Label("選擇新計畫",systemImage:"figure.run").frame(maxWidth:.infinity,minHeight:44)
                                }
                            }
                        } else { Departure66(previous:nil,started:reset) }
                    }
                    .frame(maxWidth:620).frame(maxWidth:.infinity)
                    .padding(.horizontal,18).padding(.bottom,32)
                }
                .onChange(of:tab) { _,_ in scroll.scrollTo("start",anchor:.top) }
                .onChange(of:store.plan.challenges.last?.id) { _,_ in scroll.scrollTo("start",anchor:.top) }
            }
        }
        .background { VitaBackdrop(tint:.vitaPurple) }
        .navigationTitle("升級加成").navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success,trigger:feedback)
        .sheet(isPresented:$setting) {
            NavigationStack {
                ScrollView { Departure66(previous:store.plan.challenges.last,started:reset).padding(18) }
                    .navigationTitle("新計畫").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement:.cancellationAction) { Button("取消") { setting = false } } }
            }
        }
        .sheet(item:$reward) { star in StarCard66(day:star.id) }
        .sheet(item:$note) { star in
            if let r = store.plan.challenges.last {
                Note66(round:r,day:star.id)
            }
        }
        .sheet(item:$focus) { session in
            Timer66(session:session) {
                if let r = store.plan.challenges.last, r.id == session.round,
                   r.tasks.indices.contains(session.index), r.checks[session.day]?.contains(session.index) != true,
                   r.mission(session.day,session.index) == session.mission {
                    toggle(r,day:session.day,i:session.index,showCard:false)
                }
                focus = nil
            }
        }
    }

    private func reset() { selected = nil; tab = 0; setting = false; deck = false }

    private func cockpit(_ r:Operation66,day:Int,today:Int) -> some View {
        let stats = r.stats(through:today)
        let xp = r.xp(through:today)
        let realm = min(5,max(0,(day-1)/11))
        return VStack(alignment:.leading,spacing:12) {
            Banner66(day:day,title:healthPhases[realm],line:"第 \(day) / 66 天\n" + (r.voyage?.aim.rawValue ?? "原有挑戰"))
            HStack {
                Label("Lv. \(xp/150+1)",systemImage:"star.fill").foregroundStyle(Color.vitaPurple)
                Spacer()
                Label("連續 \(stats.streak) 天",systemImage:"flame.fill").foregroundStyle(Color.vitaCoral)
                Spacer()
                Label("\(stats.total) / 66",systemImage:"rectangle.stack.fill")
            }.font(.subheadline.bold()).monospacedDigit()
            ProgressView(value:Double(xp%150),total:150).tint(Color.vitaPurple)
            HStack {
                Text("\(xp) XP · 再 \(150-xp%150) XP 升級")
                Spacer()
                Text("最長 \(stats.best) 天")
            }.font(.caption).foregroundStyle(.secondary)
        }
    }

    private func toggle(_ r:Operation66,day:Int,i:Int,showCard:Bool = true) {
        let wasDone = r.checks[day]?.contains(i) == true
        let expected = r.mission(day,i)
        guard r.canLog(day), store.update({ plan in
            guard let last = plan.challenges.indices.last, plan.challenges[last].id == r.id,
                  plan.challenges[last].mission(day,i) == expected,
                  (plan.challenges[last].checks[day]?.contains(i) == true) == wasDone else { return }
            plan.challenges[last].toggle(i,day:day)
        }), let latest = store.plan.challenges.last, latest.id == r.id, !wasDone,
              latest.checks[day]?.contains(i) == true else { return }
        feedback += 1
        if latest.complete(day) && showCard { reward = Star66(id:day) }
    }

    @ViewBuilder private func tasks(_ r:Operation66,day:Int,today:Int) -> some View {
        let done = r.checks[day] ?? []
        let canEdit = r.canLog(day)
        HStack {
            Text(day == today ? "今日任務" : "第 \(day) 天").font(.title2.bold())
            if let date = r.date(for:day) { Text(Plan.displayDate(date)).font(.caption).foregroundStyle(.secondary) }
            Spacer()
            if selected != nil && day != today && (1...66).contains(today) {
                Button("回今天") { selected = nil }.font(.subheadline)
            } else { Text("\(done.count) / \(r.tasks.count)").font(.headline.monospacedDigit()) }
        }
        if let v = r.voyage {
            Text(v.pace.rawValue + " · " + (day%11 == 0 ? "階段挑戰，全清額外 +30 XP" : v.block.tip))
                .font(.subheadline).foregroundStyle(.secondary)
        }
        if !canEdit { Text("硬派模式只開放當日打卡。").font(.caption) }
        if r.complete(day) {
            Button { reward = Star66(id:day) } label: {
                Label("全任務完成 · 查看第 \(day) 天健康卡",systemImage:"sparkles").action66()
            }
        }
        ForEach(r.tasks.indices,id:\.self) { i in
            let m = r.mission(day,i)
            let checked = done.contains(i)
            RitualCard {
                VStack(alignment:.leading,spacing:11) {
                    HStack {
                        VitaGlyph(symbol:m.icon,tint:checked ? .ritualGreen : .vitaPurple)
                        Text((r.voyage == nil ? "" : r.tasks[i]+" · ")+m.topic).font(.caption.bold())
                        Spacer()
                        Text(checked ? "已獲得 \(r.taskXP) XP" : "+\(r.taskXP) XP")
                            .font(.caption.bold()).foregroundStyle(Color.ritualGreen)
                    }
                    Text(m.title).font(.headline).strikethrough(checked)
                    if !checked && canEdit {
                        Text(m.hint).font(.subheadline).foregroundStyle(.secondary)
                    }
                    if canEdit {
                        HStack(spacing:14) {
                            if !checked {
                                Button {
                                    focus = Session66(round:r.id,day:day,index:i,mission:m)
                                } label: { Label("\(m.minutes) 分",systemImage:"timer") }
                                if let v = r.voyage, v.pace != .hard, day == today {
                                    Button {
                                        store.update { plan in
                                            guard let last = plan.challenges.indices.last,plan.challenges[last].id == r.id else { return }
                                            plan.challenges[last].exchange(day,i)
                                        }
                                    } label: { Label("換題",systemImage:"shuffle") }
                                }
                            }
                            Spacer(minLength:0)
                            Button { toggle(r,day:day,i:i) } label: {
                                Label(checked ? "取消完成" : "完成",systemImage:checked ? "arrow.uturn.backward" : "checkmark")
                                    .padding(.horizontal,14).frame(minHeight:42)
                                    .foregroundStyle(checked ? Color.secondary : Color.vitaInk)
                                    .background(checked ? Color.secondary.opacity(0.09) : Color.vitaLime,in:Capsule())
                            }.buttonStyle(.plain)
                        }.font(.subheadline.bold()).frame(minHeight:44)
                    }
                }
            }
        }
        Button { note = Star66(id:day) } label: {
            HStack {
                Image(systemName:"pencil.line")
                Text(r.reflections?[day] ?? "留一句今天的心得").multilineTextAlignment(.leading)
                Spacer()
                Image(systemName:"chevron.right")
            }.padding(16).modifier(VitaSurface())
        }.buttonStyle(.plain)
        Text("全清 +20 XP，每連續 7 天加 50 XP。漏一天會中斷連勝，挑戰照常進行。取消完成會重新計算獎勵。").font(.caption).foregroundStyle(.secondary)
    }

    private func atlas(_ r:Operation66,today:Int) -> some View {
        VStack(alignment:.leading,spacing:13) {
            Text("六個健康階段").font(.title2.bold())
            Text("點日期查看任務。綠色已全清，紫色是進行中，鎖頭代表還沒抵達。").font(.caption).foregroundStyle(.secondary)
            ForEach(0..<6,id:\.self) { c in
                let days = (c*11+1)...(c*11+11)
                RitualCard {
                    VStack(alignment:.leading,spacing:12) {
                        HStack {
                            Label(healthPhases[c],systemImage:["bed.double.fill","lungs.fill","figure.walk","drop.fill","moon.zzz.fill","medal.fill"][c]).font(.headline)
                            Spacer()
                            Text("\(days.filter { r.complete($0) }.count) / 11").font(.caption.bold())
                        }
                        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:5),count:6),spacing:8) {
                            ForEach(days,id:\.self) { d in
                                mapButton(r,day:d,today:today)
                            }
                        }
                    }
                }
            }
        }
    }

    private func mapButton(_ r:Operation66,day:Int,today:Int) -> some View {
        let done = r.complete(day)
        let color = done ? Color.vitaPine : (r.checks[day] == nil ? Color.secondary.opacity(0.09) : Color.vitaPurple.opacity(0.24))
        return Button {
            selected = day == today ? nil : day
            tab = 0
        } label: {
            Group {
                if day > today { Image(systemName:"lock.fill").foregroundStyle(.secondary) }
                else { Text("\(day)").foregroundStyle(done ? Color.white : Color.primary) }
            }
            .font(.subheadline.bold()).frame(maxWidth:.infinity,minHeight:44)
            .background(color,in:RoundedRectangle(cornerRadius:13))
            .overlay { if day == today { RoundedRectangle(cornerRadius:13).strokeBorder(Color.vitaCoral,lineWidth:2) } }
        }.buttonStyle(.plain).disabled(day > today).accessibilityLabel("第 \(day) 天" + (done ? "已完成" : ""))
    }

    private func collection(_ r:Operation66,today:Int) -> some View {
        VStack(alignment:.leading,spacing:14) {
            Text("健康卡收藏").font(.title2.bold())
            Text("每天完成所有任務就解鎖一張。每一階段最後一張是限定卡。").font(.subheadline).foregroundStyle(.secondary)
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:12) {
                ForEach(1...66,id:\.self) { n in
                    let unlocked = n <= today && r.complete(n)
                    Button { reward = Star66(id:n) } label: {
                        VStack(alignment:.leading) {
                            Text(String(format:"#%02d",n)).font(.caption.bold().monospacedDigit())
                            Spacer()
                            if !unlocked { Image(systemName:"lock.fill") }
                            Text(unlocked ? Star66(id:n).name : (n%11 == 0 ? "階段限定" : "尚未解鎖")).font(.headline)
                        }.padding(14).frame(maxWidth:.infinity,minHeight:126,alignment:.leading)
                        .foregroundStyle(unlocked ? Color.white : Color.secondary)
                        .background {
                            if unlocked { Sky66(day:n).overlay(Color.black.opacity(0.28)) }
                            else { Color.vitaSurface }
                        }.clipShape(RoundedRectangle(cornerRadius:18))
                    }.buttonStyle(.plain).disabled(!unlocked)
                }
            }
        }
    }

    @ViewBuilder private var history: some View {
        if store.plan.challenges.count > 1 {
            DisclosureGroup("歷次挑戰") {
                ForEach(Array(store.plan.challenges.dropLast().reversed())) { past in
                    DisclosureGroup("\(Plan.displayDate(past.start)) · 達標 \(past.stats(through:66).total) 天") {
                        ForEach(1...66,id:\.self) { d in
                            if past.checks[d] != nil || past.reflections?[d] != nil {
                                VStack(alignment:.leading,spacing:6) {
                                    Text("第 \(d) 天").font(.headline)
                                    ForEach(past.tasks.indices,id:\.self) { i in
                                        Label(past.mission(d,i).title,systemImage:past.checks[d]?.contains(i) == true ? "checkmark.circle.fill" : "circle")
                                    }
                                    if let text = past.reflections?[d] { Text(text).foregroundStyle(.secondary) }
                                    if past.complete(d) { Button("回看健康卡") { reward = Star66(id:d) } }
                                }.font(.subheadline).frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,8)
                            }
                        }
                        if past.voyage == nil { Text(past.tasks.joined(separator:"、")).font(.caption) }
                    }.padding(.vertical,8)
                }
            }.padding(16).modifier(VitaSurface())
        }
    }
}

private struct Session66: Identifiable {
    let id = UUID()
    let round: UUID
    let day: Int
    let index: Int
    let mission: Mission66
}

private struct Timer66: View {
    let session: Session66
    let finish: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var deadline: Date?
    @State private var remaining: TimeInterval
    private var duration: TimeInterval { Double(session.mission.minutes * 60) }

    init(session:Session66,finish:@escaping () -> Void) {
        self.session = session
        self.finish = finish
        _remaining = State(initialValue:Double(session.mission.minutes*60))
    }
    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from:.now,by:1)) { clock in
                let left = deadline.map { max(0,$0.timeIntervalSince(clock.date)) } ?? remaining
                let n = Int(ceil(left))
                ScrollView {
                    VStack(spacing:24) {
                        Text(session.mission.title).font(.title2.bold()).multilineTextAlignment(.center)
                        ZStack {
                            Circle().stroke(Color.vitaPurple.opacity(0.13),lineWidth:13)
                            Circle().trim(from:0,to:min(1,left/duration)).stroke(Color.vitaPurple,style:StrokeStyle(lineWidth:13,lineCap:.round)).rotationEffect(.degrees(-90))
                            Text(String(format:"%02d:%02d",n/60,n%60)).font(.system(size:46,weight:.bold,design:.rounded)).monospacedDigit()
                        }.frame(width:204,height:204).padding()
                        Text(n == 0 ? "時間到，可以收尾了。" : session.mission.hint).multilineTextAlignment(.center)
                        if n > 0 {
                            Button {
                                if let end = deadline {
                                    remaining = max(0,end.timeIntervalSinceNow)
                                    deadline = nil
                                } else { deadline = Date().addingTimeInterval(remaining) }
                            } label: { Text(deadline == nil ? (remaining == duration ? "開始計時" : "繼續") : "暫停").action66() }
                        }
                        Button("重設") { deadline = nil; remaining = duration }
                        Button("完成並打卡",action:finish).buttonStyle(.borderedProminent)
                        Text("離開此頁會結束計時。").font(.caption).foregroundStyle(.secondary)
                    }.padding(26)
                }.sensoryFeedback(.success,trigger:n == 0)
            }
            .navigationTitle("專心一下").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button("關閉") { dismiss() } } }
        }
    }
}

private struct Note66: View {
    let round: Operation66
    let day: Int
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    init(round:Operation66,day:Int) {
        self.round = round
        self.day = day
        _text = State(initialValue:round.reflections?[day] ?? "")
    }
    var body: some View {
        NavigationStack {
            Form {
                Section(["今天哪一步比想像中簡單？","今天想為哪件小事鼓掌？","明天想把什麼做得更輕鬆？"][(day-1)%3]) {
                    TextField("給自己的話",text:$text,axis:.vertical).lineLimit(4...10)
                    Text("\(text.count) / 280").font(.caption).foregroundStyle(.secondary)
                }
            }.navigationTitle("第 \(day) 天").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button("儲存") {
                        if store.update({ plan in
                            guard let i = plan.challenges.indices.last,plan.challenges[i].id == round.id else { return }
                            plan.challenges[i].reflect(text,day:day)
                        }) { dismiss() }
                    }.disabled(text.count > 280)
                }
            }
        }
    }
}

private struct Star66: Identifiable {
    let id: Int
    var name: String { ["規律作息","專注呼吸","活動關節","平衡補給","深度休息","建立習慣"][(id-1)/11] + " · " + String(id) }
    var message: String { ["每天固定一個時間走走。","放慢呼吸，感受腳步。","每次運動後，記下今天的感受。","為下一次訓練準備好水和點心。","早一點收起螢幕，給睡眠留點時間。","今天最容易持續的健康習慣是什麼？"][(id-1)/11] }
}

private struct StarCard66: View {
    let day: Int
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var open = false
    var body: some View {
        let star = Star66(id:day)
        ScrollView {
            VStack(spacing:20) {
                Text(day%11 == 0 ? "階段限定卡" : "健康卡已解鎖").font(.title2.bold())
                Button {
                    withAnimation(reduce ? nil : .spring(duration:0.55)) { open = true }
                } label: {
                    VStack(alignment:.leading,spacing:12) {
                        Text(String(format:"VITA   /   %02d   OF   66",day)).font(.caption.bold()).tracking(2)
                        Spacer(minLength:210)
                        if open {
                            Text(star.name).font(.largeTitle.bold())
                            Text(star.message).font(.headline).fixedSize(horizontal:false,vertical:true)
                        } else { Label("點一下翻開",systemImage:"sparkles").font(.title2.bold()) }
                    }
                    .padding(25).frame(maxWidth:.infinity,alignment:.leading).multilineTextAlignment(.leading)
                    .foregroundStyle(.white)
                    .background { LinearGradient(colors:[.clear,.black.opacity(0.8)],startPoint:.center,endPoint:.bottom).background(Sky66(day:day)) }
                    .clipShape(RoundedRectangle(cornerRadius:28))
                    .overlay { RoundedRectangle(cornerRadius:28).strokeBorder(day%11 == 0 ? Color.yellow : Color.vitaLime,lineWidth:2) }
                    .rotation3DEffect(.degrees(open || reduce ? 0 : -12),axis:(x:0,y:1,z:0))
                }.buttonStyle(.plain).sensoryFeedback(.success,trigger:open)
                Button("回到挑戰") { dismiss() }.frame(minHeight:44)
            }.padding(24).padding(.top,18).frame(maxWidth:470)
        }.presentationDragIndicator(.visible)
    }
}
