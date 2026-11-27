import Foundation

/// Where something is in "Wiederentdecken": after `stage` confirmations it comes back on `due`
public struct Resurface: Codable, Equatable, Sendable {
    /// 0, 1, 2 = waiting for the 1st/2nd/3rd return; `Resurfacing.finished` = done, never again
    public var stage: Int
    public var due: String
    public init(stage: Int, due: String) { self.stage = stage; self.due = due }
}

/// Highlights and unfinished items come back on Heute after 3, 10 and 30 days ("Behalten" moves on, "Archivieren" stops).
public enum Resurfacing {
    public static let intervals = [3, 10, 30]
    public static let finished = intervals.count
    public static let perDay = 3

    public enum Kind: Equatable, Sendable { case highlight(Highlight), item(LearnItem) }

    public struct Entry: Identifiable, Equatable, Sendable {
        public var key: String
        public var kind: Kind
        public var state: Resurface
        public var id: String { key }
    }

    public static func key(highlight id: String) -> String { "h:\(id)" }
    public static func key(item id: String) -> String { "i:\(id)" }

    /// State of something that has no entry yet: first return 3 days after it was made / added
    public static func initial(from day: String) -> Resurface {
        Resurface(stage: 0, due: DayKey.addDays(day.isEmpty ? DayKey.key(Date()) : day, intervals[0]))
    }

    /// "Behalten": next interval, after the last one it is finished
    public static func kept(_ r: Resurface, today: String) -> Resurface {
        let next = r.stage + 1
        guard next < intervals.count else { return Resurface(stage: finished, due: r.due) }
        return Resurface(stage: next, due: DayKey.addDays(today, intervals[next]))
    }

    /// Due entries today (oldest due first, at most `limit`)
    public static func due(_ p: LearnProgress, today: String, limit: Int = perDay) -> [Entry] {
        var out: [Entry] = []
        for h in p.highlights.values where !h.deleted {
            let k = key(highlight: h.id)
            let st = p.resurface[k] ?? initial(from: h.created)
            if st.stage < finished && st.due <= today { out.append(Entry(key: k, kind: .highlight(h), state: st)) }
        }
        for it in p.items.values where it.status == .queued || it.status == .inProgress {
            let k = key(item: it.id)
            let st = p.resurface[k] ?? initial(from: it.addedAt)
            if st.stage < finished && st.due <= today { out.append(Entry(key: k, kind: .item(it), state: st)) }
        }
        return Array(out.sorted { ($0.state.due, $0.key) < ($1.state.due, $1.key) }.prefix(limit))
    }

    /// Two copies: the one further along wins (stages only go forward)
    public static func merged(_ a: [String: Resurface], _ b: [String: Resurface]) -> [String: Resurface] {
        a.merging(b) { x, y in
            if x.stage != y.stage { return x.stage > y.stage ? x : y }
            return x.due >= y.due ? x : y
        }
    }
}
