import Foundation

@main
struct StrideTests {
    static func main() {
        let x = StrideMetrics(km: 10, seconds: 2700)!
        precondition(abs(x.vdot - 45.26) < 0.005 && abs((x.power ?? 0) - 47.58) < 0.005)
        precondition(x.equivalents == [1302, 2700, 5984, 12435])
        precondition(x.easy == "05:21–06:01" && x.marathon == 295 && x.threshold == 277)
        precondition(x.interval == 255 && x.repetition == 235)
        precondition(StrideMetrics(km: 0.2, seconds: 36) == nil)
        precondition(StrideMetrics(km: 5, seconds: 0) == nil)
        precondition(StrideMetrics.seconds("1:58:30") == 7110)
        precondition(StrideMetrics.seconds("45:00") == 2700)
        precondition(StrideMetrics.seconds("1:65") == nil)
        let id = "abcde-123_Q"
        for input in ["https://youtu.be/\(id)?si=test", "https://www.youtube.com/watch?v=\(id)&t=5",
                      "https://m.youtube.com/shorts/\(id)", "https://www.youtube-nocookie.com/embed/\(id)"] {
            precondition(StrideYouTube.videoID(input) == id)
        }
        for invalid in ["https://youtube.com.example/watch?v=\(id)", "https://youtu.be/short", "file:///tmp/a"] {
            precondition(StrideYouTube.videoID(invalid) == nil)
        }
        print("STRIDE metrics and video checks passed")
    }
}
