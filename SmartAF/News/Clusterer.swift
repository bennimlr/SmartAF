import Foundation

/// Fasst Berichte über dasselbe Ereignis zusammen. Klassischer Wortvergleich, keine KI:
/// zwei Titel gehören zusammen, wenn sie mehrere seltene Wörter teilen und zeitlich nah sind.
enum Clusterer {
    static let window: TimeInterval = 36 * 3600

    static func stories(from input: [Article], trust: (String) -> Int = { _ in 0 }) -> [Story] {
        // 1. Gleicher Link = gleicher Bericht (z. B. FT-Startseite und FT-World)
        var byID: [String: Article] = [:]
        for a in input {
            if let old = byID[a.id] {
                // die spezifischere Rubrik behalten
                if old.topic == .allgemein, a.topic != .allgemein { byID[a.id] = a }
            } else { byID[a.id] = a }
        }
        let articles = byID.values.sorted { $0.published > $1.published }
        let tokens = articles.map { keywords($0.title) }

        // 2. Kandidaten über gemeinsame Wörter finden; sehr häufige Wörter überspringen
        var index: [String: [Int]] = [:]
        for (i, t) in tokens.enumerated() { for w in t { index[w, default: []].append(i) } }
        var uf = UnionFind(articles.count)
        var checked = Set<Int64>()
        for (_, list) in index where list.count > 1 && list.count <= 60 {
            for x in 0..<list.count {
                for y in (x + 1)..<list.count {
                    let i = list[x], j = list[y]
                    let key = Int64(min(i, j)) << 32 | Int64(max(i, j))
                    guard checked.insert(key).inserted else { continue }
                    if same(articles[i], tokens[i], articles[j], tokens[j]) { uf.union(i, j) }
                }
            }
        }

        // 3. Gruppen bilden; Hauptbericht = vertrauenswürdigstes Medium, bei Gleichstand der früheste
        var groups: [Int: [Int]] = [:]
        for i in articles.indices { groups[uf.find(i), default: []].append(i) }
        return groups.values.map { members in
            let sorted = members.map { articles[$0] }.sorted {
                let (t0, t1) = (trust($0.outletID), trust($1.outletID))
                return t0 != t1 ? t0 > t1 : $0.published < $1.published
            }
            return Story(id: sorted.map(\.id).min()!, articles: sorted)
        }
        .sorted { $0.latest > $1.latest }
    }

    static func same(_ a: Article, _ ta: Set<String>, _ b: Article, _ tb: Set<String>) -> Bool {
        guard abs(a.published.timeIntervalSince(b.published)) <= window else { return false }
        let shared = ta.intersection(tb).count
        guard shared >= 2 else { return false }
        let ratio = Double(shared) / Double(max(1, min(ta.count, tb.count)))
        return ratio >= 0.5 || shared >= 4
    }

    /// Bedeutungstragende Wörter eines Titels, auf 6 Zeichen gekürzt (fängt Endungen ab: „Selenskyjs“ = „Selenskyj“).
    static func keywords(_ title: String) -> Set<String> {
        let words = title.lowercased()
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "de"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
        return Set(words.compactMap { w in
            guard w.count >= 3, !stopwords.contains(w), !w.allSatisfy(\.isNumber) || w.count == 4 else { return nil }
            return String(w.prefix(6))
        })
    }

    static let stopwords: Set<String> = [
        // Deutsch
        "der", "die", "das", "den", "dem", "des", "ein", "eine", "einer", "eines", "einem", "einen", "und", "oder", "aber",
        "mit", "von", "vom", "zum", "zur", "auf", "aus", "bei", "für", "fur", "nach", "über", "uber", "unter", "vor", "gegen",
        "ist", "sind", "war", "wird", "werden", "hat", "haben", "nicht", "noch", "auch", "nur", "wie", "was", "wer", "als",
        "sich", "sie", "ihr", "ihre", "sein", "seine", "mehr", "neue", "neuer", "neues", "jetzt", "heute", "soll", "will",
        "kann", "muss", "doch", "schon", "bis", "seit", "durch", "ohne", "beim", "ins", "dass", "wenn", "weil", "damit",
        "live", "liveblog", "ticker", "news", "kommentar", "analyse", "interview", "video", "podcast", "eilmeldung",
        // Englisch
        "the", "and", "for", "with", "from", "that", "this", "are", "was", "were", "has", "have", "had", "not", "but",
        "its", "his", "her", "their", "they", "will", "would", "could", "can", "into", "over", "after", "about", "amid",
        "says", "said", "say", "new", "how", "why", "what", "who", "when", "out", "more", "than", "just", "now", "you",
        "your", "our", "been", "being", "after", "before", "against", "opinion", "latest", "updates", "watch", "breaking",
    ]
}

struct UnionFind {
    private var parent: [Int]
    init(_ n: Int) { parent = Array(0..<n) }
    mutating func find(_ x: Int) -> Int {
        var r = x
        while parent[r] != r { r = parent[r] }
        var c = x
        while parent[c] != r { let n = parent[c]; parent[c] = r; c = n }
        return r
    }
    mutating func union(_ a: Int, _ b: Int) { let (ra, rb) = (find(a), find(b)); if ra != rb { parent[rb] = ra } }
}
