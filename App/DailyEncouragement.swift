import SwiftUI

struct DailyEncouragementView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("todayEncouragementIndex") private var quoteIndex = -1

    var body: some View {
        let quotes = DailyEncouragement.quotes
        let current = quotes.indices.contains(quoteIndex) ? quoteIndex : 0
        let quote = quotes[current]
        let isActive = scenePhase == .active

        VStack(alignment: .leading, spacing: 6) {
            Text(quote.chinese)
                .font(.title2.bold())
            Text(quote.english)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let film = quote.film {
                Text("《\(film)》")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Link("閱讀 Prep Edu 電影金句", destination: DailyEncouragement.source)
                .font(.footnote)
                .tint(colorScheme == .dark ? .ritualMint : .ritualGreen)
        }
        .task(id: isActive) {
            guard isActive, !Task.isCancelled else { return }
            quoteIndex = quotes.indices.contains(quoteIndex) ? (quoteIndex + 1) % quotes.count : 0
        }
    }
}

private struct DailyEncouragement {
    let chinese: String
    let english: String
    var film: String? = nil

    static let source = URL(string: "https://prepedu.com/zh-hant/blog/inspirational-movie-quotes-in-english")!

    // Entries with a film credit are excerpts. The other entries are original lines
    // inspired by the article's themes.
    static let quotes: [Self] = [
        .init(chinese: "要做就去做，沒有「試著做」這回事。",
              english: "Do or do not. There is no try.",
              film: "星際大戰五部曲：帝國大反擊"),
        .init(chinese: "把夢想寫進行事曆，替它留一個下午。",
              english: "Put your dream on the calendar and give it an afternoon."),
        .init(chinese: "願意說出自己的想法，也是一種勇氣。",
              english: "Saying what you really think takes courage."),
        .init(chinese: "就算是奇蹟，也要等上一會兒。",
              english: "Even miracles take a little time.",
              film: "仙履奇緣"),
        .init(chinese: "走不動原來的路，就找一條今天走得動的。",
              english: "If your usual route feels too hard today, find one you can manage."),
        .init(chinese: "把好奇的事做一次，看看它會把你帶去哪裡。",
              english: "Try the thing you're curious about and see where it takes you."),
        .init(chinese: "想法變了，大方承認就好。",
              english: "Give yourself permission to change your mind."),
        .init(chinese: "我們一生的所作所為，會在永恆中留下回聲。",
              english: "What we do in life echoes in eternity.",
              film: "神鬼戰士"),
        .init(chinese: "遇到瓶頸時，先找出一個可以調整的地方。",
              english: "When you're stuck, find one thing you can change."),
        .init(chinese: "想走得更遠，可以先找一個願意同行的人。",
              english: "If you want to go farther, ask someone to come along."),
        .init(chinese: "你可以用自己的話，把同一個故事說得更好。",
              english: "The same story may sound better in your own words."),
        .init(chinese: "路線變了，沿途仍有值得停留的地方。",
              english: "A detour can still have a place worth stopping for."),
        .init(chinese: "累了就歇一段，讓下一步有力氣。",
              english: "Take a breather so you have energy for the next step."),
        .init(chinese: "把難題拆成今天問得出口的一個問題。",
              english: "Turn the big problem into one question you can ask today."),
        .init(chinese: "找到一件你願意做第二遍的事。",
              english: "Find something you'd happily do twice."),
        .init(chinese: "把今天學到的事，留一點給明天用。",
              english: "Save one thing you learned today for tomorrow."),
        .init(chinese: "練到卡住時，換個方式再做一遍。",
              english: "When practice stalls, try a different approach."),
        .init(chinese: "先做出一個能拿給朋友看的版本。",
              english: "Make a first version you can show a friend."),
        .init(chinese: "稱讚大方接受，批評慢慢消化。",
              english: "Take the compliment and give yourself time to consider the criticism."),
        .init(chinese: "順利的日子，也值得停下來記住。",
              english: "Take a moment to remember the days that go well."),
        .init(chinese: "說出「我需要幫忙」，事情就有了新的走法。",
              english: "Asking for help can open up a new way forward."),
        .init(chinese: "替想了很久的計畫，做一次小規模的實驗。",
              english: "Give the idea you've been sitting on a small trial run."),
        .init(chinese: "就從你最想保留的那個習慣開始安排這一週。",
              english: "Plan your week around the habit you most want to keep."),
        .init(chinese: "留一段空白給意料之外的好事。",
              english: "Leave some room for a good surprise.")
    ]
}
