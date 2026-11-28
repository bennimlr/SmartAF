import Foundation

/// A term in your own glossary: your definition, plus where you met it
public struct GlossaryTerm: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var term: String
    /// In your own words
    public var definition: String
    public var sourceTitle: String
    public var sourceURL: String
    /// The sentence you selected it in (verbatim, optional)
    public var context: String
    public var created: String
    public var updatedAt: Double
    public var deleted: Bool

    public init(id: String = UUID().uuidString.lowercased(), term: String, definition: String, sourceTitle: String = "", sourceURL: String = "",
                context: String = "", created: String, updatedAt: Double = Date().timeIntervalSince1970 * 1000, deleted: Bool = false) {
        self.id = id; self.term = term; self.definition = definition; self.sourceTitle = sourceTitle; self.sourceURL = sourceURL
        self.context = context; self.created = created; self.updatedAt = updatedAt; self.deleted = deleted
    }

    enum CodingKeys: String, CodingKey { case id, term, definition, sourceTitle, sourceURL, context, created, updatedAt, deleted }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        term = try c.decodeIfPresent(String.self, forKey: .term) ?? ""
        definition = try c.decodeIfPresent(String.self, forKey: .definition) ?? ""
        sourceTitle = try c.decodeIfPresent(String.self, forKey: .sourceTitle) ?? ""
        sourceURL = try c.decodeIfPresent(String.self, forKey: .sourceURL) ?? ""
        context = try c.decodeIfPresent(String.self, forKey: .context) ?? ""
        created = try c.decodeIfPresent(String.self, forKey: .created) ?? ""
        updatedAt = try c.decodeIfPresent(Double.self, forKey: .updatedAt) ?? 0
        deleted = try c.decodeIfPresent(Bool.self, forKey: .deleted) ?? false
    }
}

public enum Glossary {
    public static let maxTerms = 3000
    public static let newDays = 7

    public static func visible(_ map: [String: GlossaryTerm], search: String = "") -> [GlossaryTerm] {
        let q = search.trimmingCharacters(in: .whitespaces)
        return map.values.filter { !$0.deleted && !$0.term.isEmpty }
            .filter { q.isEmpty || $0.term.localizedCaseInsensitiveContains(q) || $0.definition.localizedCaseInsensitiveContains(q) }
            .sorted { $0.term.localizedCaseInsensitiveCompare($1.term) == .orderedAscending }
    }

    /// The same term (ignoring case) already exists
    public static func existing(_ term: String, in map: [String: GlossaryTerm]) -> GlossaryTerm? {
        let t = term.trimmingCharacters(in: .whitespacesAndNewlines)
        return map.values.first { !$0.deleted && $0.term.compare(t, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
    }

    /// Terms that appear in a text as whole words (case-insensitive, also with simple German/English endings)
    public static func terms(in text: String, from map: [String: GlossaryTerm]) -> [GlossaryTerm] {
        guard !text.isEmpty else { return [] }
        return visible(map).filter { t in
            let escaped = NSRegularExpression.escapedPattern(for: t.term)
            let pattern = "(?<![\\p{L}\\p{N}])\(escaped)(s|es|en|n|e)?(?![\\p{L}\\p{N}])"
            return text.range(of: pattern, options: [.regularExpression, .caseInsensitive, .diacriticInsensitive]) != nil
        }
    }

    public static func isNew(_ t: GlossaryTerm, today: String) -> Bool {
        !t.created.isEmpty && DayKey.diffDays(today, t.created) < newDays
    }

    public static func merged(_ a: [String: GlossaryTerm], _ b: [String: GlossaryTerm]) -> [String: GlossaryTerm] {
        let m = a.merging(b) { x, y in y.updatedAt > x.updatedAt ? y : x }
        guard m.count > maxTerms else { return m }
        let drop = m.values.sorted { ($0.deleted ? 0 : 1, $0.updatedAt) < ($1.deleted ? 0 : 1, $1.updatedAt) }.prefix(m.count - maxTerms)
        var out = m
        for t in drop { out[t.id] = nil }
        return out
    }
}

/// Kontrast-Modus: other outlets on the same subject – links only, nothing generated
public enum Contrast {
    static let stop: Set<String> = ["the", "and", "for", "with", "from", "that", "this", "what", "how", "why", "into", "about", "after", "over",
                                    "der", "die", "das", "und", "mit", "von", "für", "auf", "den", "dem", "des", "ein", "eine", "einer", "nach",
                                    "wie", "was", "warum", "ist", "sind", "wird", "werden", "nicht", "auch", "über", "beim", "zum", "zur", "sich",
                                    "new", "video", "live", "says", "will", "has", "have", "are", "was", "his", "her", "its", "their",
                                    "year", "years", "jahr", "jahre", "jahren", "million", "millions", "first", "more", "most", "than",
                                    "could", "would", "after", "before", "where", "when", "which", "while", "time", "people", "world",
                                    "pictures", "photos", "bilder", "heute", "today", "week", "woche", "news", "nachrichten", "neue", "neuen"]

    /// Significant words of a title (≥ 4 letters, no stop words)
    public static func keywords(_ s: String) -> Set<String> {
        Set(s.lowercased().components(separatedBy: CharacterSet.letters.inverted)
            .filter { $0.count >= 4 && !stop.contains($0) }
            .map { $0.count > 5 && $0.hasSuffix("s") ? String($0.dropLast()) : $0 })
    }

    public static func similarity(_ a: Set<String>, _ b: Set<String>) -> Double {
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        return Double(a.intersection(b).count) / Double(a.union(b).count)
    }

    /// Items from other sources about the same subject: same curator subject, or clearly overlapping titles
    public static func others(for item: FeedItem, in pool: [FeedItem], labels: [String: ItemLabel], limit: Int = 6) -> [FeedItem] {
        let key = labels[item.id].map { Curation.subjectKey($0.subject) } ?? ""
        let kw = keywords(item.title + " " + item.summary.prefix(120))
        var seenSources = Set([item.sourceName])
        var scored: [(FeedItem, Double)] = []
        for other in pool where other.id != item.id && other.sourceName != item.sourceName {
            var score = 0.0
            if !key.isEmpty, key.split(separator: " ").count >= 2, let l = labels[other.id], Curation.subjectKey(l.subject) == key { score = 1 }
            score = max(score, similarity(kw, keywords(other.title + " " + other.summary.prefix(120))))
            if score >= 0.22 { scored.append((other, score)) }
        }
        return scored.sorted { $0.1 > $1.1 }.map(\.0).filter { seenSources.insert($0.sourceName).inserted }.prefix(limit).map { $0 }
    }
}

/// Vector math for on-device semantic search (vectors come from NLEmbedding in the app)
public enum Vectors {
    /// 0 = same direction … 2 = opposite
    public static func cosineDistance(_ a: [Double], _ b: [Double]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return 2 }
        var dot = 0.0, na = 0.0, nb = 0.0
        for i in a.indices { dot += a[i] * b[i]; na += a[i] * a[i]; nb += b[i] * b[i] }
        guard na > 0, nb > 0 else { return 2 }
        return 1 - dot / (na.squareRoot() * nb.squareRoot())
    }

    /// Best matches: sorted by distance, at most `limit`, and not much worse than the best one
    public static func nearest<ID>(_ query: [Double], _ candidates: [(ID, [Double])], limit: Int, maxDistance: Double, slack: Double = 0.12) -> [(ID, Double)] {
        let scored = candidates.map { ($0.0, cosineDistance(query, $0.1)) }.filter { $0.1 <= maxDistance }.sorted { $0.1 < $1.1 }
        guard let best = scored.first?.1 else { return [] }
        return Array(scored.filter { $0.1 <= best + slack }.prefix(limit))
    }
}

/// Ranking for the Kontrast-Modus: closeness of subject × diversity of the outlet. Links only, nothing generated.
public enum ContrastRanking {
    public struct Candidate: Sendable {
        public var item: FeedItem
        /// 0…1 subject similarity (on-device sentence vectors), 0 if unknown
        public var similarity: Double
        /// names / places / organisations shared with the current item
        public var sharedEntities: Int
        public var language: String
        public init(item: FeedItem, similarity: Double, sharedEntities: Int, language: String) {
            self.item = item; self.similarity = similarity; self.sharedEntities = sharedEntities; self.language = language
        }
    }

    public struct Context: Sendable {
        public var source: String
        public var language: String
        public var paid: Bool
        public init(source: String, language: String, paid: Bool) { self.source = source; self.language = language; self.paid = paid }
    }

    /// Outlet without section ("The Guardian – World" → "The Guardian")
    public static func outlet(_ source: String) -> String {
        var o = (source.components(separatedBy: " – ").first ?? source).trimmingCharacters(in: .whitespaces)
        for suffix in [" News", " (English)", " Nachrichten"] where o.hasSuffix(suffix) { o = String(o.dropLast(suffix.count)) }
        if o.hasPrefix("DER ") || o.hasPrefix("DIE ") { o = String(o.dropFirst(4)) }
        let aliases = ["dw": "deutsche welle", "ft": "financial times", "nyt": "new york times", "wapo": "washington post"]
        return aliases[o.lowercased()] ?? o.lowercased()
    }

    public static func score(_ c: Candidate, context: Context) -> Double {
        let relevance = max(c.similarity, min(1, Double(c.sharedEntities) * 0.25))
            + min(0.3, Double(c.sharedEntities) * 0.08)
        var diversity = 1.0
        if c.language != context.language { diversity += 0.15 }
        if c.item.isPaid != context.paid { diversity += 0.1 }
        return relevance * diversity
    }

    /// Best candidates from other outlets, one per outlet, at most `limit`
    public static func rank(_ candidates: [Candidate], context: Context, minRelevance: Double = 0.35, limit: Int = 6) -> [Candidate] {
        let mine = outlet(context.source)
        var seen = Set<String>()
        return candidates
            .filter { outlet($0.item.sourceName) != mine }
            .filter { max($0.similarity, min(1, Double($0.sharedEntities) * 0.25)) >= minRelevance }
            .sorted { score($0, context: context) > score($1, context: context) }
            .filter { seen.insert(outlet($0.item.sourceName)).inserted }
            .prefix(limit).map { $0 }
    }

    /// Wikipedia section titles that hold criticism / debate
    public static func isCriticismSection(_ title: String) -> Bool {
        let t = title.lowercased()
        return ["kritik", "criticism", "kontrovers", "controvers", "debatte", "debate", "rezeption", "reception"].contains { t.contains($0) }
    }
}
