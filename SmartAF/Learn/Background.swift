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
    struct Concept {
        let label: String
        let triggers: [String]
        let tags: [String]
    }

    static let concepts: [Concept] = [
        Concept(label: "Zinsen & Notenbanken", triggers: ["zins", "leitzins", "ezb", "notenbank", "zentralbank", "fed ", "lagarde", "powell", "interest ", "geldpolitik", "rate cut", "central bank"], tags: ["zinsen", "ezb", "geld"]),
        Concept(label: "Inflation", triggers: ["inflation", "teuerung", "verbraucherpreis", "preisanstieg", "prices", "deflation"], tags: ["inflation", "geld", "verbraucher"]),
        Concept(label: "Börse", triggers: ["börse", "aktie", "aktien", "dax ", "atx ", "dow ", "nasdaq", "wall street", "anleger", "investor", "stocks", "shares", "märkte", "etf ", "kurssturz", "rally "], tags: ["börse", "markt", "finanzen"]),
        Concept(label: "Konjunktur", triggers: ["konjunktur", "rezession", "wirtschaftswachstum", "bip ", "gdp ", "recession", "wirtschaftsleistung", "zoll ", "zölle", "tariff", "handelskrieg", "trade war", "export", "import"], tags: ["konjunktur", "wachstum", "ökonomie", "economy", "wirtschaft"]),
        Concept(label: "Arbeit", triggers: ["arbeitslos", "arbeitsmarkt", "streik", "gewerkschaft", "lohn", "löhne", "kollektivvertrag", "tarif", "jobs ", "unemployment", "strike"], tags: ["arbeit"]),
        Concept(label: "Armut & Ungleichheit", triggers: ["armut", "ungleichheit", "sozialhilfe", "mindestsicherung", "poverty", "inequality", "obdachlos"], tags: ["armut"]),
        Concept(label: "Wahlen & Demokratie", triggers: ["wahl", "wahlen", "election", "parlament", "koalition", "regierung", "kanzler", "minister", "partei", "abstimmung", "referendum", "demokrat", "populis", "opposition", "präsidentschaft", "vote "], tags: ["demokratie", "politik", "politics", "verfassung", "nationalrat"]),
        Concept(label: "Recht & Gerichte", triggers: ["gericht", "urteil", "verfassungsgericht", "höchstgericht", "court", "richter", "klage", "anklage", "gesetz", "verordnung", "staatsanwalt", "supreme court", "rechtsstaat"], tags: ["recht", "gesetz", "verfassung", "rechtsstaat", "menschenrechte"]),
        Concept(label: "Menschenrechte", triggers: ["menschenrecht", "human rights", "flüchtling", "asyl", "migration", "refugee", "folter", "pressefreiheit"], tags: ["menschenrechte", "freiheit"]),
        Concept(label: "EU", triggers: ["eu ", "eu-", "europäische union", "brüssel", "brussels", "kommission", "von der leyen", "europaparlament", "european union", "eurozone"], tags: ["eu", "europa", "euro"]),
        Concept(label: "Krieg & Sicherheit", triggers: ["krieg", "angriff", "offensive", "waffenruhe", "waffenstillstand", "front ", "truppen", "militär", "armee", "rakete", "drohne", "nato", "troops", "military", "ceasefire", "missile", "invasion", "rüstung", "bundesheer"], tags: ["krieg", "sicherheit", "konflikt", "rüstung", "frieden", "geopolitik"]),
        Concept(label: "Nahost", triggers: ["israel", "gaza", "hamas", "hisbollah", "iran", "westjordanland", "syrien", "libanon", "jemen", "middle east", "nahost", "netanjahu", "netanyahu"], tags: ["nahost", "konflikt"]),
        Concept(label: "Ukraine & Russland", triggers: ["ukraine", "ukrain", "kiew", "kyiv", "selenskyj", "zelensky", "russland", "russia", "putin", "kreml", "kremlin", "moskau", "moscow"], tags: ["ukraine", "russland", "krieg", "geopolitik"]),
        Concept(label: "China", triggers: ["china", "chines", "peking", "beijing", "xi jinping", "taiwan", "hongkong"], tags: ["china", "geopolitik"]),
        Concept(label: "Klima", triggers: ["klima", "climate", "erderwärmung", "erwärmung", "emission", "co2", "treibhaus", "hitze", "dürre", "unwetter", "überschwemmung", "hochwasser", "cop ", "weltklima", "gletscher", "flood", "heatwave"], tags: ["klima", "co2", "emissionen", "ipcc", "wetter", "umwelt"]),
        Concept(label: "Energie", triggers: ["energie", "strom", "gas ", "öl ", "erdöl", "atomkraft", "kernkraft", "windkraft", "solar", "photovoltaik", "energy", "oil ", "nuclear", "opec"], tags: ["energie", "strom", "klima"]),
        Concept(label: "Artenvielfalt", triggers: ["artensterben", "biodiversität", "artenvielfalt", "naturschutz", "wald", "regenwald", "species", "biodiversity"], tags: ["biodiversität", "artenvielfalt", "umwelt", "biologie"]),
        Concept(label: "Künstliche Intelligenz", triggers: ["ki ", "ki-", "künstliche intelligenz", "artificial intelligence", "ai ", "ai-", "chatbot", "openai", "chatgpt", "sprachmodell", "nvidia", "anthropic", "machine learning"], tags: ["ki", "ai", "informatik", "daten"]),
        Concept(label: "Digitales & Datenschutz", triggers: ["datenschutz", "hacker", "cyber", "überwachung", "dsgvo", "plattform", "social media", "tiktok", "meta ", "google", "apple", "microsoft", "privacy", "internet"], tags: ["datenschutz", "informatik", "daten", "sicherheit"]),
        Concept(label: "Gesundheit", triggers: ["gesundheit", "krank", "virus", "pandemie", "impf", "spital", "krankenhaus", "medizin", "health", "vaccine", "krebs", "cancer"], tags: ["gesundheit", "medizin", "who", "studien"]),
        Concept(label: "Psyche", triggers: ["psych", "depression", "einsamkeit", "stress", "mental", "burnout", "schlaf", "sleep"], tags: ["psychologie", "psyche", "schlaf", "gesundheit"]),
        Concept(label: "Raumfahrt", triggers: ["weltraum", "raumfahrt", "nasa", "esa ", "mond ", "mars", "spacex", "astronaut", "satellit", "teleskop", "space", "moon"], tags: ["weltraum", "weltall", "nasa", "physik"]),
        Concept(label: "Forschung", triggers: ["forscher", "forschung", "wissenschaftler", "studie", "nobelpreis", "researchers", "scientists", "physik", "chemie", "genetik", "evolution"], tags: ["wissenschaft", "science", "methode", "physik", "chemie", "biologie", "evolution"]),
        Concept(label: "Statistik & Daten", triggers: ["statistik", "umfrage", "prognose", "hochrechnung", "survey", "poll", "daten"], tags: ["statistik", "daten", "wahrscheinlichkeit"]),
        Concept(label: "Geschichte", triggers: ["jahrestag", "gedenk", "historisch", "jahre nach", "anniversary", "nationalsozialis", "holocaust", "weltkrieg", "befreiung", "mauerfall", "kalter krieg"], tags: ["geschichte", "history", "jahrestag", "zeitgeschichte", "weltkrieg", "holocaust", "nationalsozialismus"]),
        Concept(label: "Religion", triggers: ["papst", "kirche", "vatikan", "islam", "religion", "religiös", "pope", "church", "bischof"], tags: ["religion", "kirche", "bibel"]),
        Concept(label: "Kultur", triggers: ["museum", "ausstellung", "oper", "konzert", "philharmoni", "theater", "festival", "buch", "roman", "literatur", "nobelpreis für literatur", "kunst", "architekt"], tags: ["museum", "kunst", "musik", "klassik", "konzert", "literatur", "bücher", "architektur", "kunstgeschichte"]),
    ]

    /// Länder → Schlagwörter im Lernkatalog
    static let countryTags: [String: [String]] = [
        "AT": ["österreich", "wien"], "DE": ["deutschland"], "US": ["usa"], "RU": ["russland"], "UA": ["ukraine"],
        "CN": ["china"], "TR": ["türkei"], "FR": ["frankreich"], "GR": ["griechenland"],
        "IL": ["nahost"], "PS": ["nahost"], "IR": ["nahost"], "SY": ["nahost"], "LB": ["nahost"],
    ]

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
