import Foundation
import NaturalLanguage
import SmartAFCore

/// Kontrast-Modus: other perspectives on the same subject from your sources and Wikipedia – links only.
@MainActor
enum ContrastFinder {
    struct WikiLink: Hashable { var title: String; var url: URL; var section: String? }

    struct Result {
        var other: [FeedItem] = []          // "andere Sicht" (on-device classification) or all, without AI
        var complementary: [FeedItem] = []  // "ergänzend"
        var same: [FeedItem] = []           // "gleiche Meldung, andere Quelle" (same story / "gleiche Sicht")
        var entities: [String] = []         // names found in the item (chips on the Kontrast page)
        var wiki: [WikiLink] = []
        var labeled = false
        var isEmpty: Bool { other.isEmpty && complementary.isEmpty && same.isEmpty && wiki.isEmpty }
        var count: Int { other.count + complementary.count + same.count }
    }

    /// Names, places and organisations in a text (NLTagger)
    static func entities(_ text: String) -> [String] { taggedEntities(text).map(\.name) }

    /// Names with their kind; places and organisations first (better Wikipedia anchors than people)
    static func taggedEntities(_ text: String) -> [(name: String, isPerson: Bool)] {
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        var out: [(name: String, isPerson: Bool)] = []
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType,
                             options: [.omitWhitespace, .omitPunctuation, .joinNames]) { tag, range in
            if let tag, [.personalName, .placeName, .organizationName].contains(tag) {
                let e = String(text[range])
                if e.count >= 3 && !out.contains(where: { $0.name == e }) { out.append((e, tag == .personalName)) }
            }
            return true
        }
        return out.filter { !$0.isPerson } + out.filter(\.isPerson)
    }

    /// `onlyEntities`: restrict matching to these names (the chips you left switched on); nil = all found
    static func find(_ model: AppModel, item: LearnItem, query: String?, classify: Bool = false, onlyEntities: Set<String>? = nil,
                     limit: Int = 6) async -> Result {
        let feed = model.selectedFeed?.id == item.id ? model.selectedFeed : model.feedItems.values.joined().first { $0.id == item.id }
        let base = query ?? [item.title, feed?.summary, TextCache.load(item.id).map { String($0.prefix(400)) }].compactMap { $0 }.joined(separator: ". ")
        let allEnts = entities(base)
        let ents = onlyEntities.map { only in allEnts.filter { only.contains($0) } } ?? allEnts
        let lowEnts = ents.map { $0.lowercased() }
        let keywords = Contrast.keywords(base)
        let myOutlet = ContrastRanking.outlet(item.source)
        let index = SemanticIndex.shared

        // candidate pool: other outlets; prefer ones that share a name or keyword, plus the newest for semantic matching
        let pool = Array(model.feedItems.values.joined()).filter { ContrastRanking.outlet($0.sourceName) != myOutlet && $0.id != item.id && !YouTube.isShort($0) }
        var shared: [String: Int] = [:]
        var pre: [FeedItem] = []
        for f in pool {
            let t = (f.title + " " + f.summary).lowercased()
            // whole words only ("Chris" must not match "Christmas")
            let n = lowEnts.filter { e in t.range(of: "(?<![\\p{L}])\(NSRegularExpression.escapedPattern(for: e))(?![\\p{L}])", options: .regularExpression) != nil }.count
            shared[f.id] = n
            if n > 0 || !keywords.intersection(Contrast.keywords(f.title + " " + f.summary)).isEmpty { pre.append(f) }
        }
        let newest = pool.sorted { ($0.published ?? .distantPast) > ($1.published ?? .distantPast) }.prefix(120)
        var seen = Set(pre.map(\.id))
        let semanticPool = pre + newest.filter { seen.insert($0.id).inserted }
        // headline against headline: long texts embed into vectors that are close to everything
        let headline = query ?? item.title
        let near = index.nearest(to: headline, queryKey: "contrast:\(item.id):\(query?.hashValue ?? 0)",
                                 candidates: semanticPool.prefix(300).map { ("h:" + $0.id, $0.title) }, limit: 30, maxDistance: 0.5)
        // short headlines embed coarsely: only very close vectors count on their own
        // cosine distance: same story ≈ 0.25–0.4, unrelated ≈ 0.5–0.8
        let sim = Dictionary(near.map { (String($0.0.dropFirst(2)), max(0, min(1, (0.5 - $0.1) / 0.2))) }, uniquingKeysWith: max)
        let lang = index.language(of: base).rawValue
        let candidates = semanticPool.compactMap { f -> ContrastRanking.Candidate? in
            let kw = keywords.intersection(Contrast.keywords(f.title + " " + f.summary)).count
            let e = shared[f.id] ?? 0
            let s = max(sim[f.id] ?? 0, min(1, Double(kw) * 0.2))
            // relevant only with a shared name, two shared keywords, or a very close meaning
            let v = sim[f.id] ?? 0
            // two shared names, or one name / two keywords plus real closeness, or very close meaning on its own
            guard (e >= 1 && v >= 0.2) || (kw >= 2 && v >= 0.2) || e >= 2 || v >= 0.75 else { return nil }
            return .init(item: f, similarity: s, sharedEntities: e, language: s > 0 ? lang : index.language(of: f.title).rawValue)
        }
        let ranked = ContrastRanking.rank(candidates, context: .init(source: item.source, language: lang, paid: item.paid), limit: limit).map(\.item)

        var result = Result()
        result.entities = allEnts
        // the same story elsewhere (curator subject / clearly overlapping headline) goes to its own group
        let mineWords = Contrast.keywords(item.title)
        let mySubject = model.labels[item.id].map { Curation.subjectKey($0.subject) } ?? ""
        func sameStory(_ f: FeedItem) -> Bool {
            if !mySubject.isEmpty, mySubject.split(separator: " ").count >= 2, model.labels[f.id].map({ Curation.subjectKey($0.subject) }) == mySubject { return true }
            let w = Contrast.keywords(f.title)
            return Contrast.similarity(mineWords, w) >= 0.3 && mineWords.intersection(w).count >= 2
        }
        // optional: on-device classification into fixed labels (never shown as text)
        if classify, model.aiActive, !ranked.isEmpty {
            let labels = await Curator.perspectives(current: base, candidates: ranked.map { $0.title + " — " + $0.summary.prefix(160) })
            if !labels.isEmpty {
                result.labeled = true
                for (i, f) in ranked.enumerated() {
                    switch labels[i] {
                    case "andere Sicht": result.other.append(f)
                    case "gleiche Sicht": result.same.append(f)
                    default: if sameStory(f) { result.same.append(f) } else { result.complementary.append(f) }
                    }
                }
            }
        }
        if !result.labeled {
            result.same = ranked.filter(sameStory)
            result.other = ranked.filter { !sameStory($0) }
        }
        let ordered = taggedEntities(base).map(\.name)
        result.wiki = await wikipedia(entities: ordered, german: index.language(of: base) == .german)
        return result
    }

    /// The main Wikipedia article for the subject, plus its criticism / debate section if there is one
    /// Searches the first names (places / organisations first) and only accepts an article whose title contains the name
    static func wikipedia(entities: [String], german: Bool) async -> [WikiLink] {
        let lang = german ? "de" : "en"
        var found: String?
        for e in entities.prefix(3) {
            guard var c = URLComponents(string: "https://\(lang).wikipedia.org/w/api.php") else { continue }
            c.queryItems = [.init(name: "action", value: "query"), .init(name: "list", value: "search"), .init(name: "srsearch", value: e),
                            .init(name: "srlimit", value: "3"), .init(name: "format", value: "json")]
            var req = URLRequest(url: c.url!)
            req.setValue("SmartAF/1.0 (personal learning app for macOS)", forHTTPHeaderField: "User-Agent")
            guard let (data, _) = try? await URLSession.shared.data(for: req),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let hits = (json["query"] as? [String: Any])?["search"] as? [[String: Any]] else { continue }
            if let t = hits.compactMap({ $0["title"] as? String }).first(where: { $0.localizedCaseInsensitiveContains(e) }) { found = t; break }
        }
        guard let title = found else { return [] }
        var req: URLRequest
        let path = title.replacingOccurrences(of: " ", with: "_").addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? title
        guard let articleURL = URL(string: "https://\(lang).wikipedia.org/wiki/\(path)") else { return [] }
        var links = [WikiLink(title: title, url: articleURL, section: nil)]
        var p = URLComponents(string: "https://\(lang).wikipedia.org/w/api.php")!
        p.queryItems = [.init(name: "action", value: "parse"), .init(name: "page", value: title), .init(name: "prop", value: "sections"), .init(name: "format", value: "json")]
        req = URLRequest(url: p.url!)
        _ = req
        req.setValue("SmartAF/1.0 (personal learning app for macOS)", forHTTPHeaderField: "User-Agent")
        if let (d, _) = try? await URLSession.shared.data(for: req),
           let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
           let sections = (j["parse"] as? [String: Any])?["sections"] as? [[String: Any]],
           let crit = sections.first(where: { ContrastRanking.isCriticismSection(($0["line"] as? String) ?? "") }),
           let line = crit["line"] as? String, let anchor = crit["anchor"] as? String,
           let u = URL(string: articleURL.absoluteString + "#" + (anchor.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? anchor)) {
            links.append(WikiLink(title: title, url: u, section: FeedParser.plainText(line)))
        }
        return links
    }
}
