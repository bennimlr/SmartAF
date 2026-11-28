import Foundation

/// Learning activity per day (for the year heatmap) and the weekly recap – built only from your own actions
public enum Activity {
    /// Things learned + highlights made + cards reviewed (last review day) per day
    public static func daily(_ p: LearnProgress, cards: [Card]) -> [String: Int] {
        var m = p.perDay
        for h in p.highlights.values where !h.deleted && !h.created.isEmpty { m[h.created, default: 0] += 1 }
        for c in cards { if let d = c.review?.last { m[d, default: 0] += 1 } }
        return m
    }

    /// 0…4 intensity like a contribution graph
    public static func level(_ n: Int) -> Int {
        switch n { case 0: 0; case 1...2: 1; case 3...5: 2; case 6...9: 3; default: 4 }
    }

    /// Days of the heatmap: whole weeks (Monday first) ending with the week of `today`
    public static func days(endingAt today: String, weeks: Int = 53) -> [[String]] {
        let weekday = DayKey.weekdayMondayFirst(today)          // 0 = Monday
        let lastMonday = DayKey.addDays(today, -weekday)
        let firstMonday = DayKey.addDays(lastMonday, -7 * (weeks - 1))
        return (0..<weeks).map { w in (0..<7).map { d in DayKey.addDays(firstMonday, w * 7 + d) } }
    }

    public struct Week: Equatable, Sendable {
        public var from: String
        public var to: String
        public var learned: Int
        public var done: [LearnItem]
        public var highlights: [Highlight]
        public var terms: [GlossaryTerm]
        public var activeDays: Int
    }

    /// The last 7 days including today
    public static func week(_ p: LearnProgress, cards: [Card], today: String) -> Week {
        let from = DayKey.addDays(today, -6)
        func inWeek(_ d: String) -> Bool { !d.isEmpty && d >= from && d <= today }
        let doneDays = p.done
        let done = p.items.values.filter { $0.status == .done && inWeek(doneDays[$0.id] ?? "") }
            .sorted { (doneDays[$0.id] ?? "") > (doneDays[$1.id] ?? "") }
        let hs = p.highlights.values.filter { !$0.deleted && inWeek($0.created) }.sorted { $0.updatedAt > $1.updatedAt }
        let terms = p.glossary.values.filter { !$0.deleted && inWeek($0.created) }.sorted { $0.term < $1.term }
        let learned = p.perDay.filter { inWeek($0.key) }.values.reduce(0, +)
        let active = daily(p, cards: cards).filter { inWeek($0.key) && $0.value > 0 }.count
        return Week(from: from, to: today, learned: learned, done: done, highlights: hs, terms: terms, activeDays: active)
    }
}

extension DayKey {
    /// 0 = Monday … 6 = Sunday
    public static func weekdayMondayFirst(_ day: String) -> Int {
        // 2026-01-05 was a Monday
        ((diffDays(day, "2026-01-05") % 7) + 7) % 7
    }
}
