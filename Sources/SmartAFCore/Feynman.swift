import Foundation

/// A key point of a source – always text from the source itself (lead sentences, your highlights, chapter titles)
public struct KeyPoint: Hashable, Identifiable, Sendable {
    public var text: String
    /// Where it is: "Absatz 1", "Dein Highlight", "Kapitel 3:14"
    public var origin: String
    public var id: String { origin + text }
    public init(text: String, origin: String) { self.text = text; self.origin = origin }
}

/// The Feynman gatekeeper: your own summary in at most 3 sentences, compared with key points from the source.
/// Nothing is generated – matching only decides which source points your words cover.
public enum Feynman {
    public static let maxSentences = 3
    public static let maxPoints = 8

    public static func sentences(_ text: String) -> [String] {
        text.replacingOccurrences(of: "\n", with: " ")
            .components(separatedBy: CharacterSet(charactersIn: ".!?"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.split(separator: " ").count >= 2 }
    }

    /// Key points: first sentences of the lead paragraphs, your highlights, chapter titles (in that order, de-duplicated)
    public static func keyPoints(paragraphs: [String], highlights: [String], chapters: [Chapter]) -> [KeyPoint] {
        var out: [KeyPoint] = []
        var seen = Set<String>()
        func add(_ text: String, _ origin: String) {
            let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard t.split(separator: " ").count >= 3, seen.insert(t.lowercased()).inserted else { return }
            out.append(KeyPoint(text: t.count > 220 ? String(t.prefix(220)) + " …" : t, origin: origin))
        }
        var leads = 0
        for (i, p) in paragraphs.prefix(4).enumerated() where leads < 3 {
            if let first = sentences(p).first, first.count > 40 { add(first + ".", "Absatz \(i + 1)"); leads += 1 }
        }
        for h in highlights.prefix(3) { add(h, "Dein Highlight") }
        for c in chapters.prefix(6) { add(c.title, "Kapitel \(Transcript.clock(Double(c.seconds)))") }
        return Array(out.prefix(maxPoints))
    }

    /// Share of a point's significant words that appear in your summary (0…1), with simple stem matching
    public static func coverage(of point: String, by summary: String) -> Double {
        let p = stems(point), s = stems(summary)
        guard !p.isEmpty else { return 0 }
        return Double(p.filter { w in s.contains { $0.hasPrefix(w) || w.hasPrefix($0) } }.count) / Double(p.count)
    }

    static func stems(_ text: String) -> [String] {
        Array(Contrast.keywords(text)).map { String($0.prefix(6)) }
    }

    public struct Result: Equatable, Sendable {
        public var covered: [KeyPoint]
        public var missed: [KeyPoint]
    }

    /// Keyword-only check (the app adds on-device sentence similarity on top)
    public static func check(summary: String, points: [KeyPoint], threshold: Double = 0.34) -> Result {
        var r = Result(covered: [], missed: [])
        for p in points { if coverage(of: p.text, by: summary) >= threshold { r.covered.append(p) } else { r.missed.append(p) } }
        return r
    }
}

/// Your 1–5 star rating of what a source gave you, per item (feeds the signal score per source)
public struct SourceRating: Codable, Equatable, Sendable {
    public var source: String
    public var stars: Int
    public var day: String
    public var updatedAt: Double
    public init(source: String, stars: Int, day: String, updatedAt: Double = Date().timeIntervalSince1970 * 1000) {
        self.source = source; self.stars = max(1, min(5, stars)); self.day = day; self.updatedAt = updatedAt
    }
}

public enum Ratings {
    /// Average and count for a source name
    public static func average(_ ratings: [String: SourceRating], source: String) -> (average: Double, count: Int)? {
        let mine = ratings.values.filter { $0.source == source }
        guard !mine.isEmpty else { return nil }
        return (Double(mine.map(\.stars).reduce(0, +)) / Double(mine.count), mine.count)
    }

    public static func merged(_ a: [String: SourceRating], _ b: [String: SourceRating]) -> [String: SourceRating] {
        a.merging(b) { x, y in y.updatedAt > x.updatedAt ? y : x }
    }
}
