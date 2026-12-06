import SwiftUI

struct DailyEncouragementView: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("todayQuoteIndex") private var quoteIndex = -1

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
            Text(quote.attribution)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .task(id: isActive) {
            guard isActive, !Task.isCancelled else { return }
            quoteIndex = quotes.indices.contains(quoteIndex) ? (quoteIndex + 1) % quotes.count : 0
        }
    }
}

struct DailyEncouragement {
    let chinese: String
    let english: String
    let attribution: String

    static let quotes: [Self] = {
        var quotes = curatedQuotes
        // Spread Goggins's quotes evenly through the rotation.
        for (index, quote) in gogginsQuotes.enumerated().reversed() {
            let position = index * curatedQuotes.count / gogginsQuotes.count
            quotes.insert(quote, at: position)
        }
        return quotes
    }()

    private static let goggins = "大衛·戈金斯（David Goggins）"

    private static let gogginsQuotes: [Self] = [
        .init(chinese: "心態能彌補起點的差距。",
              english: "Mindset is the great equalizer.",
              attribution: goggins),
        .init(chinese: "唯有在生活中遇到阻力，才能成長。",
              english: "You have to have friction in your life to gain growth.",
              attribution: goggins),
        .init(chinese: "你由自己塑造。",
              english: "You create your own self.",
              attribution: goggins),
        .init(chinese: "對我來說，走完全程就已經贏了。",
              english: "Victory for me wasn't winning, it was just finishing.",
              attribution: goggins),
        .init(chinese: "逃避現實，是最安逸的舒適圈。",
              english: "Denial is the ultimate comfort zone.",
              attribution: goggins),
        .init(chinese: "我為自己定下標準。",
              english: "I set my own standard.",
              attribution: goggins),
        .init(chinese: "我的成功，始於學會如何面對失敗。",
              english: "So the first part of my success was learning how to fail properly.",
              attribution: goggins),
        .init(chinese: "我們都能成為比現在更好的人。",
              english: "We all have the potential to be so much more.",
              attribution: goggins),
        .init(chinese: "要走出困境，就得願意面對痛苦。",
              english: "You have to be willing to suffer to get to the other side.",
              attribution: goggins),
        .init(chinese: "先看清現實，才知道從哪裡開始。",
              english: "You have to have the truth to have a starting point.",
              attribution: goggins),
        .init(chinese: "心理韌性是一種生活方式。",
              english: "Mental toughness is a lifestyle.",
              attribution: goggins),
        .init(chinese: "我和別人不同的地方，在於我想弄清楚自己是誰。",
              english: "What was different about me was that I wanted to figure myself out.",
              attribution: goggins),
        .init(chinese: "你的對手是你自己。",
              english: "It's you against you.",
              attribution: goggins),
        .init(chinese: "人會透過學習、習慣和故事而改變。",
              english: "Human beings change through study, habit, and stories.",
              attribution: goggins),
        .init(chinese: "我們得重新掌握自己的思緒。",
              english: "We have to regain control of our mind.",
              attribution: goggins),
        .init(chinese: "我想繼續成長。",
              english: "I want to keep evolving.",
              attribution: goggins),
        .init(chinese: "走自己的路也可以。",
              english: "It's ok not to follow the crowd.",
              attribution: goggins),
        .init(chinese: "當時困住我的，是我自己的想法。",
              english: "My mind was shackling me.",
              attribution: goggins)
    ]
}
