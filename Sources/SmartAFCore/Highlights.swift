import Foundation

/// A passage you marked, with your own note. `quote` is always verbatim from the source text (checked before
/// saving); video and podcast highlights carry the timestamp instead of / in addition to a quote.
public struct Highlight: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var itemId: String
    public var itemTitle: String
    public var source: String
    /// The item's link (article, video or episode)
    public var url: String
    public var format: ItemFormat
    public var quote: String
    /// "Warum relevant? / In eigenen Worten" – required
    public var note: String
    /// Seconds into the video / episode
    public var timestamp: Double?
    public var topicId: String?
    /// Day it was made (yyyy-MM-dd)
    public var created: String
    public var updatedAt: Double
    /// Deleted highlights stay as a tombstone so the deletion syncs
    public var deleted: Bool

    public init(id: String = UUID().uuidString.lowercased(), itemId: String, itemTitle: String, source: String, url: String,
                format: ItemFormat, quote: String, note: String, timestamp: Double? = nil, topicId: String? = nil,
                created: String, updatedAt: Double = Date().timeIntervalSince1970 * 1000, deleted: Bool = false) {
        self.id = id; self.itemId = itemId; self.itemTitle = itemTitle; self.source = source; self.url = url
        self.format = format; self.quote = quote; self.note = note; self.timestamp = timestamp; self.topicId = topicId
        self.created = created; self.updatedAt = updatedAt; self.deleted = deleted
    }

    enum CodingKeys: String, CodingKey { case id, itemId, itemTitle, source, url, format, quote, note, timestamp, topicId, created, updatedAt, deleted }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        itemId = try c.decodeIfPresent(String.self, forKey: .itemId) ?? ""
        itemTitle = try c.decodeIfPresent(String.self, forKey: .itemTitle) ?? ""
        source = try c.decodeIfPresent(String.self, forKey: .source) ?? ""
        url = try c.decodeIfPresent(String.self, forKey: .url) ?? ""
        format = try c.decodeIfPresent(ItemFormat.self, forKey: .format) ?? .article
        quote = try c.decodeIfPresent(String.self, forKey: .quote) ?? ""
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        timestamp = try c.decodeIfPresent(Double.self, forKey: .timestamp)
        topicId = try c.decodeIfPresent(String.self, forKey: .topicId)
        created = try c.decodeIfPresent(String.self, forKey: .created) ?? ""
        updatedAt = try c.decodeIfPresent(Double.self, forKey: .updatedAt) ?? 0
        deleted = try c.decodeIfPresent(Bool.self, forKey: .deleted) ?? false
    }

    /// Link that jumps back: text fragment for articles, `t=` for videos and episodes
    public var sourceLink: String { Highlights.link(url: url, quote: quote, timestamp: timestamp, format: format) }
}

public enum Highlights {
    public static let maxQuote = 1200
    public static let maxNote = 1500
    public static let maxCount = 2000
    public static let minNote = 3

    /// Whitespace and typographic quotes / dashes do not count as differences; everything else must match exactly
    public static func normalized(_ s: String) -> String {
        var t = s
        for (a, b) in [("\u{00A0}", " "), ("„", "\""), ("“", "\""), ("”", "\""), ("‚", "'"), ("‘", "'"), ("’", "'"), ("«", "\""), ("»", "\""),
                       ("–", "-"), ("—", "-"), ("\u{00AD}", "")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        return t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    /// The quote really appears in the source text
    public static func isVerbatim(_ quote: String, in text: String) -> Bool {
        let q = normalized(quote)
        guard !q.isEmpty else { return false }
        return normalized(text).contains(q)
    }

    /// Why a highlight cannot be saved yet (nil = fine)
    public static func problem(quote: String, note: String, timestamp: Double?, sourceText: String?) -> String? {
        let n = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.count < minNote { return "Bitte schreib in eigenen Worten, warum das relevant ist." }
        if n.count > maxNote { return "Die Notiz ist zu lang." }
        if quote.isEmpty { return timestamp == nil ? "Markiere eine Stelle im Text." : nil }
        if quote.count > maxQuote { return "Die Markierung ist zu lang (höchstens \(maxQuote) Zeichen)." }
        guard let sourceText, isVerbatim(quote, in: sourceText) else { return "Das Zitat steht so nicht im Text – bitte direkt im Text markieren." }
        return nil
    }

    public static func link(url: String, quote: String, timestamp: Double?, format: ItemFormat) -> String {
        if let t = timestamp {
            let s = Int(t)
            switch format {
            case .video:
                guard var c = URLComponents(string: url) else { return url }
                c.queryItems = (c.queryItems ?? []).filter { $0.name != "t" } + [URLQueryItem(name: "t", value: "\(s)s")]
                return c.string ?? url
            default:
                return url.components(separatedBy: "#").first! + "#t=\(s)"
            }
        }
        guard !quote.isEmpty else { return url }
        return url.components(separatedBy: "#").first! + "#:~:text=" + textFragment(quote)
    }

    /// `start,end` for long quotes (first and last words), else the whole quote, percent-encoded
    public static func textFragment(_ quote: String) -> String {
        let words = normalized(quote).split(separator: " ").map(String.init)
        func enc(_ s: String) -> String {
            s.addingPercentEncoding(withAllowedCharacters: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))) ?? s
        }
        if words.count <= 8 { return enc(words.joined(separator: " ")) }
        return enc(words.prefix(4).joined(separator: " ")) + "," + enc(words.suffix(4).joined(separator: " "))
    }

    /// Visible highlights, newest first; search in quote, note, title and source
    public static func visible(_ map: [String: Highlight], search: String = "") -> [Highlight] {
        let q = search.trimmingCharacters(in: .whitespaces)
        return map.values.filter { !$0.deleted }
            .filter { q.isEmpty || [$0.quote, $0.note, $0.itemTitle, $0.source].contains { $0.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil } }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    /// Keeps the synced list small: oldest tombstones first, then the oldest highlights
    public static func pruned(_ map: [String: Highlight]) -> [String: Highlight] {
        guard map.count > maxCount else { return map }
        let order = map.values.sorted { ($0.deleted ? 0 : 1, $0.updatedAt) < ($1.deleted ? 0 : 1, $1.updatedAt) }
        var m = map
        for h in order.prefix(map.count - maxCount) { m[h.id] = nil }
        return m
    }
}
