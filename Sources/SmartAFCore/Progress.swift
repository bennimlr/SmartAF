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
    /// Things you acted on (Später / started / done / archived / dropped): id → item with status and progress
    public var items: [String: LearnItem] = [:]
    /// Highlights with your own notes: id → highlight (deleted ones stay as tombstones)
    public var highlights: [String: Highlight] = [:]
    /// Your star ratings per item (source name inside): item id → rating
    public var ratings: [String: SourceRating] = [:]
    /// Your glossary: id → term (deleted ones stay as tombstones)
    public var glossary: [String: GlossaryTerm] = [:]
    /// "Wiederentdecken": "h:<highlight>" / "i:<item>" → stage and next day
    public var resurface: [String: Resurface] = [:]
    /// Sources moved to another topic: source id → topic id
    public var topicOverrides: [String: String] = [:]
    /// Elements hidden with "Ablenkungen ausblenden": site → CSS selectors
    public var hiddenSelectors: [String: [String]] = [:]
    /// Milliseconds since 1970 (portable)
    public var updatedAt: Double = 0

    /// Synced copy stays small: older finished items are dropped beyond this
    public static let maxItems = 1500

    public init() {}

    enum CodingKeys: String, CodingKey { case seen, done, perDay, addedSources, hiddenSources, enabledSources, items, hiddenSelectors, topicOverrides, highlights, resurface, glossary, ratings, updatedAt }

    /// Every field is optional in the stored JSON, so copies written by older versions still load
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        seen = try c.decodeIfPresent([String: String].self, forKey: .seen) ?? [:]
        done = try c.decodeIfPresent([String: String].self, forKey: .done) ?? [:]
        perDay = try c.decodeIfPresent([String: Int].self, forKey: .perDay) ?? [:]
        addedSources = try c.decodeIfPresent([String: [ContentSource]].self, forKey: .addedSources) ?? [:]
        hiddenSources = try c.decodeIfPresent(Set<String>.self, forKey: .hiddenSources) ?? []
        enabledSources = try c.decodeIfPresent(Set<String>.self, forKey: .enabledSources) ?? []
        items = (try? c.decodeIfPresent([String: LearnItem].self, forKey: .items)) ?? [:]
        hiddenSelectors = (try? c.decodeIfPresent([String: [String]].self, forKey: .hiddenSelectors)) ?? [:]
        topicOverrides = (try? c.decodeIfPresent([String: String].self, forKey: .topicOverrides)) ?? [:]
        highlights = (try? c.decodeIfPresent([String: Highlight].self, forKey: .highlights)) ?? [:]
        resurface = (try? c.decodeIfPresent([String: Resurface].self, forKey: .resurface)) ?? [:]
        glossary = (try? c.decodeIfPresent([String: GlossaryTerm].self, forKey: .glossary)) ?? [:]
        ratings = (try? c.decodeIfPresent([String: SourceRating].self, forKey: .ratings)) ?? [:]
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
        m.hiddenSelectors = newer.hiddenSelectors
        m.topicOverrides = newer.topicOverrides
        // per item: the newer change wins
        m.items.merge(other.items) { a, b in b.updatedAt > a.updatedAt ? b : a }
        m.resurface = Resurfacing.merged(m.resurface, other.resurface)
        m.glossary = Glossary.merged(m.glossary, other.glossary)
        m.ratings = Ratings.merged(m.ratings, other.ratings)
        m.highlights = Highlights.pruned(m.highlights.merging(other.highlights) { a, b in b.updatedAt > a.updatedAt ? b : a })
        m.pruneItems()
        m.updatedAt = max(updatedAt, other.updatedAt)
        return m
    }

    public mutating func markSeen(_ id: String, day: String) {
        if seen[id] == nil { seen[id] = day }
        updatedAt = Date().timeIntervalSince1970 * 1000
    }

    public mutating func markDone(_ id: String, day: String) {
        if var item = items[id], item.status != .done {
            item.status = .done
            item.updatedAt = Date().timeIntervalSince1970 * 1000
            items[id] = item
        }
        guard done[id] == nil else { return }
        done[id] = day
        seen[id] = seen[id] ?? day
        perDay[day, default: 0] += 1
        updatedAt = Date().timeIntervalSince1970 * 1000
    }

    /// Status of an item (from the list, or `done` from before items existed)
    public func status(_ id: String) -> ItemStatus {
        if let s = items[id]?.status { return s }
        return done[id] != nil ? .done : .new
    }

    /// Store an item with a new status; done also counts for the day and the streak
    public mutating func setStatus(_ item: LearnItem, _ status: ItemStatus, day: String, now: Double = Date().timeIntervalSince1970 * 1000) {
        var it = items[item.id] ?? item
        if it.addedAt.isEmpty { it.addedAt = day }
        it.status = status
        it.updatedAt = now
        items[item.id] = it
        updatedAt = now
        if status == .done { markDone(item.id, day: day) }
        pruneItems()
    }

    /// News: "Gelesen" takes it off the page on every device, but it does not count as learned (like Android)
    public mutating func markRead(_ item: LearnItem, day: String, now: Double = Date().timeIntervalSince1970 * 1000) {
        var it = items[item.id] ?? item
        if it.addedAt.isEmpty { it.addedAt = day }
        it.status = .done
        it.updatedAt = now
        items[item.id] = it
        if seen[item.id] == nil { seen[item.id] = day }
        updatedAt = now
        pruneItems()
    }

    public mutating func setProgress(_ id: String, _ progress: Double, now: Double = Date().timeIntervalSince1970 * 1000) {
        guard var it = items[id] else { return }
        it.progress = progress
        if it.status == .new || it.status == .queued { it.status = .inProgress }
        it.updatedAt = now
        items[id] = it
        updatedAt = now
    }

    /// Keeps the synced list under `maxItems`: open items stay, the oldest finished ones go first
    public mutating func pruneItems() {
        guard items.count > Self.maxItems else { return }
        let rank: (ItemStatus) -> Int = { s in
            switch s { case .new: 0; case .dropped: 1; case .done: 2; case .archived: 3; case .queued, .inProgress: 9 }
        }
        let removable = items.values.filter { rank($0.status) < 9 }
            .sorted { (rank($0.status), $0.updatedAt) < (rank($1.status), $1.updatedAt) }
        for it in removable.prefix(items.count - Self.maxItems) { items[it.id] = nil }
    }

    /// News items stay on the list for this many days unless pinned as timeless knowledge
    public static let newsExpiryDays = 7

    /// Pin an item as "zeitloses Wissen" (or unpin it)
    public mutating func setPinned(_ item: LearnItem, _ on: Bool, day: String, now: Double = Date().timeIntervalSince1970 * 1000) {
        var it = items[item.id] ?? item
        if it.addedAt.isEmpty { it.addedAt = day }
        if items[item.id] == nil && it.status == .new { it.status = .queued }
        it.pinned = on
        it.updatedAt = now
        items[item.id] = it
        updatedAt = now
    }

    /// Open news items older than 7 days are archived automatically, unless pinned. Returns how many.
    @discardableResult
    public mutating func expireNews(today: String, now: Double = Date().timeIntervalSince1970 * 1000) -> Int {
        var n = 0
        for (id, var it) in items where it.topicId == "news" && !it.pinned && [.new, .queued, .inProgress].contains(it.status)
            && !it.addedAt.isEmpty && DayKey.diffDays(today, it.addedAt) >= Self.newsExpiryDays {
            it.status = .archived
            it.updatedAt = now
            items[id] = it
            n += 1
        }
        if n > 0 { updatedAt = now }
        return n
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
