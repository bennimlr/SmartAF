import Foundation

/// „Hintergrund zur Meldung“: sucht zu einer Nachricht passende Lernquellen aus dem kuratierten Katalog.
/// Rein regelbasiert über Stichwörter, Länder und Rubrik. Es wird kein Text erzeugt, nur ausgewählt.
enum Background {
    struct Match: Identifiable, Hashable {
        let resource: Resource
        /// Warum die Quelle passt (z. B. „Zinsen“, „Österreich“)
        let reason: String
        let score: Int
        var id: String { resource.id }
    }

    /// Ein Begriff aus den Nachrichten und die Schlagwörter der Lernquellen, die dazu gehören.
    /// Auslöser werden am Wortanfang verglichen („zins“ trifft „Zinsen“, „Leitzins“ nicht).
    /// Ein Leerzeichen am Ende heißt: nur das ganze Wort („ai “ trifft nicht „aid“).
    struct Concept: Decodable, Sendable {
        let label: String
        let triggers: [String]
        let tags: [String]
    }

    /// Aus `data/themen.json` (gemeinsam mit der Android-App)
    static let concepts: [Concept] = SharedData.themen.concepts

    /// Länder → Schlagwörter im Lernkatalog
    static let countryTags: [String: [String]] = SharedData.themen.countryTags

    /// Welche Lernkategorie zur Rubrik einer Meldung passt
    static let topicCategory: [Topic: String] = [
        .politik: "politik", .wirtschaft: "wirtschaft", .wissenschaft: "wissenschaft", .technik: "technik", .kultur: "kultur",
    ]

    /// Begriffe, die in einem Text vorkommen (in Reihenfolge der Liste)
    static func concepts(in text: String) -> [Concept] {
        let lower = " " + Geo.tokens(text).joined(separator: " ") + " "
        return concepts.filter { c in c.triggers.contains { lower.contains(" " + $0) } }
    }

    /// Passende Lernquellen, beste zuerst, höchstens `limit`.
    static func matches(title: String, summary: String = "", countries: [String] = [], topic: Topic = .allgemein,
                        catalog: LearningCatalog = .shared, limit: Int = 5) -> [Match] {
        // Titel zählt doppelt: er sagt am klarsten, worum es geht
        let inTitle = concepts(in: title)
        let inText = concepts(in: summary).filter { c in !inTitle.contains { $0.label == c.label } }
        var weights: [String: (Int, String)] = [:]   // Schlagwort → (Gewicht, Grund)
        func add(_ tag: String, _ w: Int, _ why: String) {
            if (weights[tag]?.0 ?? 0) < w { weights[tag] = (w, why) }
        }
        for c in inTitle { for (i, t) in c.tags.enumerated() { add(t, i == 0 ? 4 : 3, c.label) } }
        for c in inText { for (i, t) in c.tags.enumerated() { add(t, i == 0 ? 2 : 1, c.label) } }
        for id in countries.prefix(2) {
            let name = Geo.byID[id]?.name ?? id
            for t in countryTags[id] ?? [] { add(t, 2, name) }
        }
        guard !weights.isEmpty else { return [] }

        let preferred = topicCategory[topic]
        var out: [Match] = []
        var seen = Set<String>()
        for cat in catalog.categories {
            for r in cat.resources where seen.insert(r.id).inserted {
                var score = 0
                var best: (Int, String) = (0, "")
                for t in r.tags {
                    if let w = weights[t] {
                        score += w.0
                        if w.0 > best.0 { best = w }
                    }
                }
                guard score > 0 else { continue }
                if cat.id == preferred { score += 1 }
                out.append(Match(resource: r, reason: best.1, score: score))
            }
        }
        // Nicht zu viel vom Gleichen: höchstens zwei Quellen derselben Stelle
        var perSource: [String: Int] = [:]
        return out
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.resource.title < $1.resource.title }
            .filter { m in
                perSource[m.resource.source, default: 0] += 1
                return perSource[m.resource.source]! <= 2
            }
            .prefix(limit).map { $0 }
    }

    static func matches(for story: Story, countries: [String], catalog: LearningCatalog = .shared, limit: Int = 5) -> [Match] {
        let lead = story.lead
        let others = story.articles.dropFirst().prefix(3).map(\.title).joined(separator: " ")
        return matches(title: lead.title, summary: lead.summary + " " + others, countries: countries,
                       topic: story.topic, catalog: catalog, limit: limit)
    }

    /// Suchbegriff fürs Nachschlagen: ein erkannter Begriff, sonst das erste Land, sonst das längste Wort des Titels
    static func lookupTerm(title: String, countries: [String]) -> String {
        if let c = countries.first.flatMap({ Geo.byID[$0] }) { return c.name }
        let words = title.components(separatedBy: CharacterSet.letters.inverted)
            .filter { $0.count > 3 && !Clusterer.stopwords.contains($0.lowercased()) }
        return words.max { $0.count < $1.count } ?? title
    }
}
