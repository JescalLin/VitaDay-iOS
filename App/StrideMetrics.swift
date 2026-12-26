import Foundation

/// Same units and training estimates as STRIDE core.mjs. Keep race results separate from goals.
struct StrideMetrics {
    let vdot: Double
    let power: Double?
    let easy: String
    let marathon: Int
    let threshold: Int
    let interval: Int
    let repetition: Int
    let equivalents: [Int]

    static func time(_ sec: Int) -> String {
        let mmss = String(format: "%02d:%02d", sec / 60 % 60, sec % 60)
        return sec >= 3600 ? "\(sec / 3600):" + mmss : mmss
    }

    static func seconds(_ text: String) -> Int? {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "：", with: ":").split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count) else { return nil }
        var value = 0
        for (index, part) in parts.enumerated() {
            guard !part.isEmpty, part.count <= 3, part.allSatisfy({ $0.isNumber }),
                  let n = Int(part), n >= 0, index == 0 || n < 60 else { return nil }
            value = value * 60 + n
        }
        return value > 0 ? value : nil
    }

    private static func score(_ km: Double, _ seconds: Double) -> Double {
        let t = seconds / 60
        let v = km * 1000 / t
        let oxygen = -4.6 + 0.182258 * v + 0.000104 * v * v
        return oxygen / (0.8 + 0.1894393 * exp(-0.012778 * t) + 0.2989558 * exp(-0.1932605 * t))
    }

    init?(km: Double, seconds: Int) {
        let s = Double(seconds)
        guard (1.5...42.195).contains(km), (120...960).contains(s / km) else { return nil }
        let v = Self.score(km, s)
        guard (10...100).contains(v) else { return nil }
        vdot = v
        power = Self.rq(km * 1000, s)
        func pace(_ f: Double) -> Double {
            let root = sqrt(0.182258 * 0.182258 + 0.000416 * (4.6 + v * f))
            return 60000 * 0.000208 / (root - 0.182258)
        }
        let times = [5.0, 10, 21.0975, 42.195].map { d -> Int in
            var lo = d * 80, hi = d * 2000
            for _ in 0..<48 {
                let mid = (lo + hi) / 2
                if Self.score(d, mid) > v { lo = mid } else { hi = mid }
            }
            return Int(hi.rounded())
        }
        equivalents = times
        easy = Self.time(Int(pace(0.73).rounded())) + "–" + Self.time(Int(pace(0.63).rounded()))
        marathon = Int((Double(times[3]) / 42.195).rounded())
        threshold = Int(pace(0.88).rounded())
        interval = Int(pace(0.975).rounded())
        repetition = Int((pace(0.975) - 20 + min(5, max(0, (v - 47) * 5 / 3))).rounded())
    }

    // KFCS v4 public calculator calibration from STRIDE power.mjs, not live RQ.
    private static let anchors: [Double] = [
        32641.68046, 31149.45875, 29787.70707, 28540.03098, 27392.67236, 26334, 25359, 24391, 23556, 22727, 21991,
        21299, 20603, 20043, 19506, 18896, 18372, 17912, 17499, 17049, 16649, 16218, 15770, 15347, 14973, 14667,
        14263, 13915, 13540, 13341, 13021, 12766, 12542, 12277, 12091, 11890, 11702, 11497, 11342, 11168, 10985,
        10844, 10727, 10595, 10425, 10294, 10107, 9933, 9828, 9680, 9496, 9390, 9299, 9193, 9088, 8940, 8720,
        8606, 8501, 8404, 8325, 8246, 8137, 7902, 7823, 7745, 7669, 7530, 7477, 7425, 7320, 7240, 7186, 7160,
        7134, 7107,
    ]
    private static func rq(_ metres: Double, _ seconds: Double) -> Double? {
        let mile = metres == 1600 || abs(metres - 1609.344) < 0.05
        let m = mile ? 1500 : metres
        var previous: Double?
        for (i, anchor) in anchors.enumerated() {
            let level = Double(i + 15)
            let k = 1.0594 - 0.04467 * exp(-max(level, 30) / 13.15)
            var t = anchor * pow(max(m, 5000) / 42195, k)
            if m < 5000 { t *= pow(max(m, 3000) / 5000, 1.061) }
            if m < 3000 { t *= pow(m / 3000, 1.095) }
            if mile { t *= pow(1609.344 / 1500, 1.135) }
            if seconds == t { return level }
            if seconds > t {
                guard let prev = previous else { return nil }
                return level - (seconds - t) / (prev - t)
            }
            previous = t
        }
        return nil
    }
}

enum StrideYouTube {
    static func videoID(_ input: String) -> String? {
        guard let url = URLComponents(string: input.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host?.lowercased(), ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
              url.user == nil, url.password == nil, url.port == nil else { return nil }
        let parts = url.path.split(separator: "/").map(String.init)
        let video: String?
        if ["youtu.be", "www.youtu.be"].contains(host), parts.count == 1 {
            video = parts[0]
        } else if ["youtube.com","www.youtube.com","m.youtube.com","music.youtube.com","www.youtube-nocookie.com"].contains(host) {
            if parts == ["watch"] { video = url.queryItems?.first(where: { $0.name == "v" })?.value }
            else if parts.count == 2, ["shorts","live","embed"].contains(parts[0]) { video = parts[1] }
            else { return nil }
        } else { return nil }
        guard let id = video, id.utf8.count == 11,
              id.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) != nil else { return nil }
        return id
    }
}
