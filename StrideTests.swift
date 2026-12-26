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
        let suite = "VitaTests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let directory = StrideDirectory(defaults)
        let secret = UUID().uuidString
        precondition(directory.login("admin", "wrong") == nil)
        precondition(!directory.add(as: "family", name: "new", password: secret))
        precondition(!directory.add(as: "admin", name: " ADMIN ", password: secret))
        precondition(directory.add(as: "admin", name: "Family", password: secret))
        precondition(directory.login("family", secret) == "family")
        precondition(!directory.add(as: "admin", name: "family", password: secret))
        precondition(directory.change(name: "family", old: secret, new: secret + "2"))
        precondition(directory.login("family", secret) == nil)
        precondition(directory.toggle(as: "admin", name: "family"))
        precondition(directory.login("family", secret + "2") == nil)
        precondition(directory.toggle(as: "admin", name: "family"))
        precondition(StrideDirectory(defaults).login("family", secret + "2") == "family")
        var lesson = StrideLesson()
        lesson.checkedAt = Date()
        let legacy = try! JSONEncoder().encode(lesson)
        lesson = try! JSONDecoder().decode(StrideLesson.self, from: legacy)
        precondition(lesson.completed(by: "admin") != nil && lesson.completed(by: "family") == nil)
        lesson.check("family")
        precondition(lesson.completed(by: "family") != nil)
        lesson.check("family")
        precondition(lesson.completed(by: "family") == nil && lesson.completed(by: "admin") != nil)
        lesson.target = "family"
        precondition(!lesson.visible(to: "other") && lesson.visible(to: "admin"))
        lesson.check("other")
        precondition(lesson.completed(by: "other") == nil)
        var series = lesson.weekly(4)
        precondition(Set(series.map(\.id)).count == 4 && series[1].checkedAt == nil)
        series[1].check("family")
        precondition(series[1].completed(by: "family") == nil)
        let tcx = """
        <TrainingCenterDatabase><Activities><Activity Sport="Running">
        <Lap StartTime="2026-02-02T01:00:00.000Z"><TotalTimeSeconds>1200</TotalTimeSeconds>
        <DistanceMeters>5000</DistanceMeters><Track><Trackpoint><DistanceMeters>1500</DistanceMeters></Trackpoint></Track></Lap>
        <Lap StartTime="2026-02-02T01:20:00Z"><TotalTimeSeconds>1500</TotalTimeSeconds>
        <DistanceMeters>5000</DistanceMeters></Lap></Activity></Activities></TrainingCenterDatabase>
        """
        let run = StrideTCX().parse(Data(tcx.utf8))
        precondition(run?.1 == 10 && run?.2 == 2700)
        precondition(StrideTCX().parse(Data(tcx.replacingOccurrences(of: "Running", with: "Biking").utf8)) == nil)
        print("Login, role checks, course migration, repeats and TCX passed")
    }
}
