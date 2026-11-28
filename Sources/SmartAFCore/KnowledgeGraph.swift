import Foundation

/// Wissens-Graph: your items, highlights and glossary terms as nodes; links from highlights to their item,
/// from terms to items that mention them, and between items of the same topic that share a term.
public enum KnowledgeGraph {
    public enum Kind: String, Sendable { case item, highlight, term }

    public struct Node: Identifiable, Hashable, Sendable {
        public var id: String
        public var label: String
        public var kind: Kind
        public var topicId: String?
    }

    public struct Edge: Hashable, Sendable {
        public var a: String
        public var b: String
    }

    public static let maxItems = 80

    public static func build(items: [LearnItem], highlights: [Highlight], terms: [GlossaryTerm], text: (String) -> String) -> (nodes: [Node], edges: [Edge]) {
        let hs = highlights.filter { !$0.deleted }
        let withHighlights = Set(hs.map(\.itemId))
        let chosen = items.filter { withHighlights.contains($0.id) || $0.status == .done || $0.status == .inProgress }
            .sorted { $0.updatedAt > $1.updatedAt }.prefix(maxItems)
        var nodes: [Node] = chosen.map { Node(id: "i:\($0.id)", label: $0.title, kind: .item, topicId: $0.topicId) }
        let itemIDs = Set(chosen.map(\.id))
        var edges = Set<Edge>()
        for h in hs where itemIDs.contains(h.itemId) {
            nodes.append(Node(id: "h:\(h.id)", label: h.quote.isEmpty ? h.note : h.quote, kind: .highlight, topicId: h.topicId))
            edges.insert(Edge(a: "h:\(h.id)", b: "i:\(h.itemId)"))
        }
        var termItems: [String: [String]] = [:]
        let visibleTerms = terms.filter { !$0.deleted && !$0.term.isEmpty }
        for it in chosen {
            let t = text(it.id) + " " + it.title + " " + hs.filter { $0.itemId == it.id }.map { $0.quote + " " + $0.note }.joined(separator: " ")
            for term in Glossary.terms(in: t, from: Dictionary(uniqueKeysWithValues: visibleTerms.map { ($0.id, $0) })) {
                termItems[term.id, default: []].append(it.id)
            }
        }
        for term in visibleTerms where termItems[term.id] != nil || visibleTerms.count <= 30 {
            nodes.append(Node(id: "t:\(term.id)", label: term.term, kind: .term, topicId: nil))
            for i in termItems[term.id] ?? [] { edges.insert(Edge(a: "t:\(term.id)", b: "i:\(i)")) }
        }
        // items of the same topic that share a term
        for ids in termItems.values where ids.count > 1 {
            for x in ids { for y in ids where x < y { edges.insert(Edge(a: "i:\(x)", b: "i:\(y)")) } }
        }
        return (nodes, Array(edges).sorted { ($0.a, $0.b) < ($1.a, $1.b) })
    }

    /// Simple deterministic force layout in a unit square (0…1): repulsion between all nodes, springs along edges
    public static func layout(_ nodes: [Node], _ edges: [Edge], iterations: Int = 250) -> [String: (x: Double, y: Double)] {
        let n = nodes.count
        guard n > 0 else { return [:] }
        var gen = UInt64(1469598103934665603)
        func rnd() -> Double { gen ^= gen << 13; gen ^= gen >> 7; gen ^= gen << 17; return Double(gen % 10_000) / 10_000 }
        var px = (0..<n).map { _ in rnd() }, py = (0..<n).map { _ in rnd() }
        let index = Dictionary(uniqueKeysWithValues: nodes.enumerated().map { ($0.element.id, $0.offset) })
        let springs = edges.compactMap { e -> (Int, Int)? in
            guard let a = index[e.a], let b = index[e.b] else { return nil }
            return (a, b)
        }
        let k = 0.9 / Double(max(1, n)).squareRoot()
        for step in 0..<iterations {
            let temp = 0.08 * (1 - Double(step) / Double(iterations)) + 0.002
            var dx = [Double](repeating: 0, count: n), dy = [Double](repeating: 0, count: n)
            for i in 0..<n {
                for j in (i + 1)..<n {
                    var vx = px[i] - px[j], vy = py[i] - py[j]
                    var d2 = vx * vx + vy * vy
                    if d2 < 1e-6 { vx = 0.01; vy = 0.01; d2 = 2e-4 }
                    let f = k * k / d2
                    dx[i] += vx * f; dy[i] += vy * f; dx[j] -= vx * f; dy[j] -= vy * f
                }
            }
            for (a, b) in springs {
                let vx = px[a] - px[b], vy = py[a] - py[b]
                let d = max(1e-3, (vx * vx + vy * vy).squareRoot())
                let f = d / k
                dx[a] -= vx * f; dy[a] -= vy * f; dx[b] += vx * f; dy[b] += vy * f
            }
            for i in 0..<n {
                // gentle pull to the centre so unconnected nodes stay on screen
                dx[i] += (0.5 - px[i]) * 0.05; dy[i] += (0.5 - py[i]) * 0.05
                let len = max(1e-9, (dx[i] * dx[i] + dy[i] * dy[i]).squareRoot())
                px[i] += dx[i] / len * min(len, temp); py[i] += dy[i] / len * min(len, temp)
                px[i] = min(0.97, max(0.03, px[i])); py[i] = min(0.97, max(0.03, py[i]))
            }
        }
        var out: [String: (x: Double, y: Double)] = [:]
        for (i, node) in nodes.enumerated() { out[node.id] = (px[i], py[i]) }
        return out
    }
}

/// Audio-Briefing: your recent highlights and notes as plain sentences to read aloud (only your text and the
/// original quotes – nothing generated)
public enum Briefing {
    public struct Part: Hashable, Sendable {
        public var text: String
        public var highlightID: String
    }

    public static func parts(_ highlights: [Highlight], today: String, days: Int = 14, limit: Int = 12) -> [Part] {
        highlights.filter { !$0.deleted && !$0.created.isEmpty && DayKey.diffDays(today, $0.created) <= days }
            .sorted { $0.updatedAt > $1.updatedAt }
            .prefix(limit)
            .map { h in
                var t = "Aus „\(h.itemTitle)“."
                if !h.quote.isEmpty { t += " Zitat: \(h.quote)." }
                if !h.note.isEmpty { t += " Deine Notiz: \(h.note)" }
                return Part(text: t, highlightID: h.id)
            }
    }

    /// About 150 spoken words a minute
    public static func minutes(_ parts: [Part]) -> Int {
        let words = parts.reduce(0) { $0 + ReadingTime.words($1.text) }
        return words == 0 ? 0 : max(1, Int((Double(words) / 150).rounded()))
    }
}
