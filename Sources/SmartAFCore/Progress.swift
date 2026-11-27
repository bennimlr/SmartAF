import Foundation

/// What the user did in SmartAF, independent of the platform. Stored locally and as one JSON string
/// in Firestore (users/{uid}/tracker/smartaf, field "data"), so a later Android app can share it.
public struct LearnProgress: Codable, Equatable, Sendable {
    /// Seen Wikipedia articles / videos / feed items: id → day first seen
    public var seen: [String: String] = [:]
    /// Things marked as "read / watched": id → day
    public var done: [String: String] = [:]
    /// Number of things learned per day ("2026-11-27": 3)
    public var perDay: [String: Int] = [:]
    /// Sources the user added per topic id
    public var addedSources: [String: [ContentSource]] = [:]
    /// Ids of built-in sources the user switched off
    public var hiddenSources: Set<String> = []
    /// Ids of optional built-in sources (e.g. subscriptions like the FT) the user switched on
    public var enabledSources: Set<String> = []
    /// Milliseconds since 1970 (portable)
    public var updatedAt: Double = 0

    public init() {}

    enum CodingKeys: String, CodingKey { case seen, done, perDay, addedSources, hiddenSources, enabledSources, updatedAt }

    /// Every field is optional in the stored JSON, so copies written by older versions still load
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        seen = try c.decodeIfPresent([String: String].self, forKey: .seen) ?? [:]
        done = try c.decodeIfPresent([String: String].self, forKey: .done) ?? [:]
        perDay = try c.decodeIfPresent([String: Int].self, forKey: .perDay) ?? [:]
        addedSources = try c.decodeIfPresent([String: [ContentSource]].self, forKey: .addedSources) ?? [:]
        hiddenSources = try c.decodeIfPresent(Set<String>.self, forKey: .hiddenSources) ?? []
        enabledSources = try c.decodeIfPresent(Set<String>.self, forKey: .enabledSources) ?? []
        updatedAt = try c.decodeIfPresent(Double.self, forKey: .updatedAt) ?? 0
    }

    /// Combine two copies (other device + this one): nothing learned is lost.
    public func merged(with other: LearnProgress) -> LearnProgress {
        var m = self
        m.seen.merge(other.seen) { min($0, $1) }
        m.done.merge(other.done) { min($0, $1) }
        m.perDay.merge(other.perDay) { max($0, $1) }
        let newer = other.updatedAt > updatedAt ? other : self
        m.addedSources = newer.addedSources
        m.hiddenSources = newer.hiddenSources
        m.enabledSources = newer.enabledSources
        m.updatedAt = max(updatedAt, other.updatedAt)
        return m
    }

    public mutating func markSeen(_ id: String, day: String) {
        if seen[id] == nil { seen[id] = day }
        updatedAt = Date().timeIntervalSince1970 * 1000
    }

    public mutating func markDone(_ id: String, day: String) {
        guard done[id] == nil else { return }
        done[id] = day
        seen[id] = seen[id] ?? day
        perDay[day, default: 0] += 1
        updatedAt = Date().timeIntervalSince1970 * 1000
    }

    /// Days in a row (up to today) with at least one thing learned
    public func streak(today: String) -> Int {
        var n = 0
        var day = today
        if (perDay[day] ?? 0) == 0 { day = DayKey.addDays(day, -1) }
        while (perDay[day] ?? 0) > 0 { n += 1; day = DayKey.addDays(day, -1) }
        return n
    }
}

/// A grade made on this Mac that still has to reach Firestore (kept on disk while offline).
public struct PendingGrade: Codable, Equatable, Sendable {
    public var cardID: String
    public var review: Review
    public var day: String
    public var type: String
    public var category: String
    public var full: Bool         // grade ≥ good
    public var any: Bool          // grade ≥ hard
    public var old: Bool          // card at least 30 days old
    public var retentionBucket: String?

    public init(before: Card, after: Card, grade: Grade, day: String) {
        cardID = after.id
        review = after.review ?? Review()
        self.day = day
        type = after.type.rawValue
        category = after.categoryKey
        full = grade.rawValue >= 2
        any = grade.rawValue >= 1
        old = DayKey.diffDays(day, before.created ?? day) >= 30
        retentionBucket = SRS.retentionBucket(card: before, today: day)
    }

    /// Firestore writes, matching what Schicht Habits' recordGrade + gradeCard do
    public var writes: [FirestoreWrite] {
        let reviewObj = FirestoreValue.plain(review)
        var stats: [[String]: Int] = [["stats", type, "n"]: 1, ["stats", type, "full"]: full ? 1 : 0, ["stats", type, "any"]: any ? 1 : 0]
        if old { stats[["stats", type, "n30"]] = 1; stats[["stats", type, "full30"]] = full ? 1 : 0; stats[["stats", type, "any30"]] = any ? 1 : 0 }
        if let b = retentionBucket {
            stats[["stats", "retention", b, "n"]] = 1
            stats[["stats", "retention", b, "ok"]] = any ? 1 : 0
            stats[["stats", "retentionCat", category, "n"]] = 1
            stats[["stats", "retentionCat", category, "ok"]] = any ? 1 : 0
        }
        return [
            .update(path: "cards/\(cardID)", fields: ["review": reviewObj, "due": review.due ?? day], mask: ["review", "due"]),
            .increment(path: "tracker/knowledge", counters: stats),
            .increment(path: "tracker/state", counters: [["logs", day, "_reviews"]: 1]),
        ]
    }
}
