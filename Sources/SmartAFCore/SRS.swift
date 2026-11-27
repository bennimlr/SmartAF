import Foundation

public enum Grade: Int, CaseIterable, Sendable {
    case again = 0, hard = 1, good = 2, easy = 3
    public var label: String {
        switch self { case .again: "Nochmal"; case .hard: "Schwer"; case .good: "Gut"; case .easy: "Leicht" }
    }
    public var emoji: String {
        switch self { case .again: "😕"; case .hard: "🤔"; case .good: "🙂"; case .easy: "😎" }
    }
}

/// Spaced repetition – a 1:1 port of Schicht Habits (static/core.js nextReview, static/learn.js buildQueue),
/// so a card graded on the Mac gets exactly the date the web app would give it.
public enum SRS {
    public static let defaultNewPerDay = 10
    public static let reviewXP = 2
    public static let reviewClearXP = 10

    /// Simplified SM-2. Returns the new review state (without count/first).
    public static func nextReview(_ review: Review?, grade: Grade, today: String) -> Review {
        var r = review ?? Review()
        switch grade {
        case .again:
            r.lapses += 1
            r.reps = 0
            r.interval = 1
            r.ease = max(1.3, r.ease - 0.2)
        case .hard:
            r.interval = r.reps == 0 ? 2 : max(2, jsRound(Double(r.interval) * 1.2))
            r.ease = max(1.3, r.ease - 0.15)
        case .good:
            r.interval = r.reps == 0 ? 3 : r.reps == 1 ? 7 : jsRound(Double(r.interval) * r.ease)
            r.reps += 1
        case .easy:
            r.interval = r.reps == 0 ? 5 : jsRound(Double(max(r.interval, 3)) * r.ease * 1.3)
            r.ease += 0.15
            r.reps += 1
        }
        r.interval = min(r.interval, 365)
        r.ease = Double(jsRound(r.ease * 100)) / 100
        r.due = DayKey.addDays(today, r.interval)
        r.last = today
        return r
    }

    /// recordGrade: next review + answer counter + the day the card was first learned
    public static func graded(_ card: Card, grade: Grade, today: String) -> Card {
        var c = card
        let first = card.review?.first ?? (card.isNew ? today : nil)
        var r = nextReview(card.review, grade: grade, today: today)
        r.count = (card.review?.count ?? 0) + 1
        r.first = first
        c.review = r
        return c
    }

    /// JavaScript Math.round (halves round up, also for negatives)
    static func jsRound(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }

    public struct Queue: Equatable, Sendable {
        public var ids: [String]
        public var reviews: Int
        public var fresh: Int
        public var heldBack: Int
    }

    /// Cards to review today: due reviews (oldest first) plus a limited number of new cards,
    /// mixed round-robin across categories. `categories` limits the queue to some categories.
    public static func buildQueue(_ cards: [Card], today: String, newLimit: Int = defaultNewPerDay,
                                  categories: Set<String>? = nil, interleave: Bool = true) -> Queue {
        let inScope: (Card) -> Bool = { categories == nil || categories!.contains($0.categoryKey) }
        let due = cards.filter { inScope($0) && $0.due <= today }
        let reviews = due.filter { !$0.isNew }.sorted { $0.due < $1.due }
        let fresh = due.filter { $0.isNew }.sorted { ($0.created ?? "") < ($1.created ?? "") }
        let introduced = cards.filter { $0.review?.first == today }.count
        let allowed = max(0, newLimit - introduced)
        let picked = reviews + fresh.prefix(allowed)
        let ordered = interleave ? interleaveByCategory(picked) : picked
        return Queue(ids: ordered.map(\.id), reviews: reviews.count, fresh: min(allowed, fresh.count),
                     heldBack: max(0, fresh.count - allowed))
    }

    public static func interleaveByCategory(_ cards: [Card]) -> [Card] {
        var order: [String] = []
        var groups: [String: [Card]] = [:]
        for c in cards {
            if groups[c.categoryKey] == nil { order.append(c.categoryKey) }
            groups[c.categoryKey, default: []].append(c)
        }
        var out: [Card] = []
        var i = 0
        while out.count < cards.count {
            for g in order { if let list = groups[g], i < list.count { out.append(list[i]) } }
            i += 1
        }
        return out
    }

    /// Expected reviews for the next `days` days (overdue cards count for today)
    public static func forecast(_ cards: [Card], today: String, days: Int = 7, newLimit: Int = defaultNewPerDay) -> [Int] {
        var perDay = Array(repeating: 0, count: days)
        var newLeft = cards.filter(\.isNew).count
        for c in cards where !c.isNew {
            let d = max(0, DayKey.diffDays(c.due, today))
            if d < days { perDay[d] += 1 }
        }
        for i in 0..<days where newLeft > 0 {
            let n = min(newLimit, newLeft)
            perDay[i] += n
            newLeft -= n
        }
        return perDay
    }

    /// Bucket for the retention statistics (same keys as Schicht Habits' RETENTION_BUCKETS)
    public static func retentionBucket(card: Card, today: String) -> String? {
        guard let last = card.review?.last, (card.review?.count ?? 0) > 0 else { return nil }
        let gap = max(1, DayKey.diffDays(today, last))
        switch gap {
        case ...3: return "d3"
        case ...10: return "d10"
        case ...30: return "d30"
        case ...90: return "d90"
        default: return "long"
        }
    }
}
