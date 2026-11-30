import Foundation
import SmartAFCore

/// A searchable piece of your archive: a paragraph of a saved article, a stretch of a transcript, or a highlight
struct Passage: Identifiable, Hashable {
    enum Kind: Hashable { case paragraph, transcript, highlight }
    var id: String
    var itemId: String
    var title: String
    var source: String
    var section: String
    var text: String
    var kind: Kind
    var timestamp: Double?
    var format: ItemFormat
    var url: String
    var highlight: Highlight?
}

/// ⌘K search: word matches first, then on-device semantic matches (NLEmbedding sentence vectors, same language)
@MainActor
final class ArchiveSearch {
    static let shared = ArchiveSearch()
    private var passages: [Passage] = []
    private var builtKey = ""
    static let maxPassages = 1500

    /// Collects passages from cached reader texts, transcripts and highlights (local only)
    func build(_ model: AppModel) {
        let key = "\(model.progress.items.count)-\(model.progress.highlights.count)-\(model.progress.updatedAt)"
        guard key != builtKey else { return }
        builtKey = key
        var out: [Passage] = []
        for h in Highlights.visible(model.progress.highlights) {
            out.append(Passage(id: "h:\(h.id)", itemId: h.itemId, title: h.itemTitle, source: h.source,
                               section: h.timestamp.map { Transcript.clock($0) } ?? "Highlight",
                               text: [h.quote, h.note].filter { !$0.isEmpty }.joined(separator: " — "),
                               kind: .highlight, timestamp: h.timestamp, format: h.format, url: h.url, highlight: h))
        }
        let items = model.progress.items.values.sorted { $0.updatedAt > $1.updatedAt }
        for it in items {
            if let blocks = TextCache.loadBlocks(it.id) {
                var n = 0
                for b in blocks where (b.kind == "p" || b.kind == "li" || b.kind == "blockquote") && b.text.count > 60 {
                    n += 1
                    out.append(Passage(id: "p:\(it.id)#\(n)", itemId: it.id, title: it.title, source: it.source, section: "Absatz \(n)",
                                       text: b.text, kind: .paragraph, timestamp: nil, format: it.format, url: it.url))
                }
            }
            if let lines = TextCache.loadTranscript(it.id) {
                // stretches of ~4 lines
                for i in stride(from: 0, to: lines.count, by: 4) {
                    let chunk = lines[i..<min(i + 4, lines.count)]
                    out.append(Passage(id: "t:\(it.id)#\(i)", itemId: it.id, title: it.title, source: it.source,
                                       section: Transcript.clock(chunk.first!.start), text: chunk.map(\.text).joined(separator: " "),
                                       kind: .transcript, timestamp: chunk.first!.start, format: .video, url: it.url))
                }
            }
            if out.count > Self.maxPassages { break }
        }
        passages = Array(out.prefix(Self.maxPassages))
    }

    var count: Int { passages.count }

    /// Paragraphs and transcript stretches of other items, most recently used items first (for the inspector)
    func recentPassages(excluding itemId: String, limit: Int) -> [Passage] {
        Array(passages.lazy.filter { $0.kind != .highlight && $0.itemId != itemId && $0.text.count >= 80 }.prefix(limit))
    }

    func search(_ query: String, limit: Int = 8) -> [Passage] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2 else { return [] }
        let words = q.lowercased().split(separator: " ").map(String.init)
        let keyword = passages.filter { p in
            let t = (p.text + " " + p.title).lowercased()
            return words.allSatisfy { t.contains($0) }
        }
        var result = Array(keyword.prefix(limit))
        if result.count < limit && q.split(separator: " ").count >= 2 || q.count >= 5 {
            let pool = passages.filter { p in !result.contains(where: { $0.id == p.id }) }.prefix(700)
            let near = SemanticIndex.shared.nearest(to: q, queryKey: "search:\(q)", candidates: pool.map { ($0.id, $0.text) },
                                                    limit: limit - result.count, maxDistance: 0.45)
            let byID = Dictionary(uniqueKeysWithValues: pool.map { ($0.id, $0) })
            result += near.compactMap { byID[$0.0] }
        }
        return result
    }

    /// Snippet around the first matching word, with the words marked
    static func snippet(_ p: Passage, query: String) -> AttributedString {
        let words = query.lowercased().split(separator: " ").map(String.init).filter { $0.count >= 2 }
        var text = p.text
        if let w = words.first, let r = text.lowercased().range(of: w) {
            let start = text.distance(from: text.startIndex, to: r.lowerBound)
            if start > 80 { text = "… " + String(text.dropFirst(start - 60)) }
        }
        if text.count > 240 { text = String(text.prefix(240)) + " …" }
        var a = AttributedString(text)
        let lower = text.lowercased()
        for w in words {
            var from = lower.startIndex
            while let r = lower.range(of: w, range: from..<lower.endIndex) {
                if let ar = Range(r, in: a) { a[ar].backgroundColor = Theme.accentSoft; a[ar].foregroundColor = Theme.accent }
                from = r.upperBound
            }
        }
        return a
    }
}
