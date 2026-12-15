import Foundation

/// Numbers for the dashboard, derived from dictation history.
struct Stats {
    static let typingWPM = 40.0

    var total = 0
    var today = 0
    var week = 0
    var streak = 0
    var wordsToday = 0
    var wordsAll = 0
    var wpm = 0
    var minutesSaved = 0
    /// Words per day, keyed by start of day.
    var dailyWords: [Date: Int] = [:]
    private var dailyCount: [Date: Int] = [:]

    init() {}

    init(history: [HistoryItem], now: Date = Date()) {
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: now)
        let weekStart = cal.date(byAdding: .day, value: -6, to: todayStart)!
        var spokenWords = 0
        var spokenSeconds = 0.0
        var savedSeconds = 0.0

        for item in history {
            let day = cal.startOfDay(for: item.date)
            let words = item.words
            let seconds = item.seconds ?? Double(words) / 2.5 // ~150 wpm if unknown
            total += 1
            wordsAll += words
            if day == todayStart { today += 1; wordsToday += words }
            if day >= weekStart { week += 1 }
            dailyWords[day, default: 0] += words
            dailyCount[day, default: 0] += 1
            if let s = item.seconds, s > 0.5 { spokenWords += words; spokenSeconds += s }
            savedSeconds += Double(words) / Self.typingWPM * 60 - seconds
        }

        wpm = spokenSeconds > 0 ? Int((Double(spokenWords) / spokenSeconds * 60).rounded()) : 0
        minutesSaved = max(0, Int((savedSeconds / 60).rounded()))

        var day = dailyWords[todayStart] != nil ? todayStart : cal.date(byAdding: .day, value: -1, to: todayStart)!
        while dailyWords[day] != nil {
            streak += 1
            day = cal.date(byAdding: .day, value: -1, to: day)!
        }
    }

    /// Last `n` days, oldest first.
    func lastDays(_ n: Int) -> [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return (0..<n).reversed().map { cal.date(byAdding: .day, value: -$0, to: today)! }
    }

    func recentWords(_ n: Int = 30) -> [Int] { lastDays(n).map { dailyWords[$0] ?? 0 } }

    func recentCount(_ n: Int = 30) -> Int { lastDays(n).reduce(0) { $0 + (dailyCount[$1] ?? 0) } }
}
