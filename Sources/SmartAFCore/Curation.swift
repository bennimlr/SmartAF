import Foundation

/// What the on-device model decided about one item. Only used for sorting, filtering and grouping –
/// none of it is ever shown as text (the `subject` is an internal grouping key).
public struct ItemLabel: Codable, Equatable, Sendable {
    /// Topic id from `Topics.all`
    public var topic: String
    /// 0 = short-lived news noise … 3 = timeless, explains something
    public var value: Int
    /// Too basic or too niche
    public var offLevel: Bool
    /// A few lowercase English keywords naming the story / subject (for grouping duplicates)
    public var subject: String

    public init(topic: String, value: Int, offLevel: Bool = false, subject: String = "") {
        self.topic = topic; self.value = max(0, min(3, value)); self.offLevel = offLevel; self.subject = subject
    }
}

/// The same story from several outlets, shown once ("auch bei: BBC, ZDF")
public struct ItemGroup: Identifiable, Equatable, Sendable {
    public var main: FeedItem
    public var others: [FeedItem]
    public var id: String { main.id }
    public init(main: FeedItem, others: [FeedItem]) { self.main = main; self.others = others }
    public var alsoAt: [String] {
        var seen = Set([main.sourceName])
        return others.map(\.sourceName).filter { seen.insert($0).inserted }
    }
}

/// Pure helpers for the curator (testable without the model)
public enum Curation {
    public static let batchSize = 20
    /// "Nur Lohnendes" keeps items with at least this value
    public static let worthwhile = 2

    /// Items that still need a label
    public static func pending(_ items: [FeedItem], labels: [String: ItemLabel]) -> [FeedItem] {
        var seen = Set<String>()
        return items.filter { labels[$0.id] == nil && seen.insert($0.id).inserted }
    }

    public static func batches<T>(_ xs: [T], size: Int = batchSize) -> [[T]] {
        guard size > 0 else { return [xs] }
        return stride(from: 0, to: xs.count, by: size).map { Array(xs[$0..<min($0 + size, xs.count)]) }
    }

    /// Order-independent key: "Black hole – evaporation" and "evaporation black holes" match
    public static func subjectKey(_ s: String) -> String {
        let stop: Set<String> = ["the", "a", "an", "of", "and", "in", "on", "to", "for", "with"]
        let words = s.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count > 1 && !stop.contains($0) }
            .map { $0.count > 3 && $0.hasSuffix("s") ? String($0.dropLast()) : $0 }
        return Set(words).sorted().joined(separator: " ")
    }

    /// Groups items about the same subject (different outlets) and identical links, keeping the order
    /// of first appearance; the first item of a group is the one shown.
    public static func groups(_ items: [FeedItem], labels: [String: ItemLabel]) -> [ItemGroup] {
        var result: [ItemGroup] = []
        var indexByKey: [String: Int] = [:]
        for item in items {
            var keys = ["link:\(item.link)"]
            if let l = labels[item.id] {
                let k = subjectKey(l.subject)
                if k.split(separator: " ").count >= 2 { keys.append("subject:\(l.topic):\(k)") }
            }
            if let i = keys.compactMap({ indexByKey[$0] }).first {
                if result[i].main.link != item.link && !result[i].others.contains(where: { $0.link == item.link }) {
                    result[i].others.append(item)
                }
                for k in keys { indexByKey[k] = i }
            } else {
                result.append(ItemGroup(main: item, others: []))
                for k in keys { indexByKey[k] = result.count - 1 }
            }
        }
        return result
    }

    /// Most worthwhile first (unlabeled items count as average), newest first within the same value.
    /// With `onlyWorthwhile`, only labeled items of value ≥ 2 that are not too basic / niche remain.
    public static func sorted(_ items: [FeedItem], labels: [String: ItemLabel], onlyWorthwhile: Bool) -> [FeedItem] {
        let kept = onlyWorthwhile ? items.filter { labels[$0.id].map { $0.value >= worthwhile && !$0.offLevel } ?? false } : items
        func score(_ i: FeedItem) -> Double {
            guard let l = labels[i.id] else { return 1.5 }
            return Double(l.value) - (l.offLevel ? 1 : 0)
        }
        return kept.enumerated().sorted { a, b in
            let sa = score(a.element), sb = score(b.element)
            if sa != sb { return sa > sb }
            let da = a.element.published ?? .distantPast, db = b.element.published ?? .distantPast
            if da != db { return da > db }
            return a.offset < b.offset
        }.map(\.element)
    }

    public struct Candidate: Sendable {
        public var item: FeedItem
        public var topic: String
        public var value: Int
        public init(item: FeedItem, topic: String, value: Int) { self.item = item; self.topic = topic; self.value = value }
    }

    /// "Dein Tag": about `count` unseen items spread over different topics, best first, round-robin over
    /// topics. Topics already covered today come last (only used when nothing else is left).
    public static func dailyPicks(_ candidates: [Candidate], coveredToday: Set<String>, isSeen: (String) -> Bool, count: Int = 5) -> [FeedItem] {
        var byTopic: [String: [Candidate]] = [:]
        var seenIDs = Set<String>()
        for c in candidates where !isSeen(c.item.id) && c.value > 0 && seenIDs.insert(c.item.id).inserted {
            byTopic[c.topic, default: []].append(c)
        }
        for k in byTopic.keys {
            byTopic[k]!.sort { a, b in
                if a.value != b.value { return a.value > b.value }
                return (a.item.published ?? .distantPast) > (b.item.published ?? .distantPast)
            }
        }
        // fresh topics first, then by their best item, then by name (stable)
        let order = byTopic.keys.sorted { a, b in
            let ca = coveredToday.contains(a), cb = coveredToday.contains(b)
            if ca != cb { return !ca }
            let va = byTopic[a]!.first!.value, vb = byTopic[b]!.first!.value
            if va != vb { return va > vb }
            return a < b
        }
        var picks: [FeedItem] = []
        var round = 0
        while picks.count < count {
            var added = false
            for t in order where picks.count < count {
                if let list = byTopic[t], round < list.count {
                    // a covered topic only gets a pick when the fresh ones are used up
                    if coveredToday.contains(t) && order.contains(where: { !coveredToday.contains($0) && round < (byTopic[$0]?.count ?? 0) }) { continue }
                    picks.append(list[round].item)
                    added = true
                }
            }
            if !added { break }
            round += 1
        }
        return picks
    }
}
