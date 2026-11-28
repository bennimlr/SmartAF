import Foundation

/// Country and language of an outlet (for flags and the Kontrast filters)
public enum Outlets {
    public struct Info: Equatable, Sendable { public var flag: String; public var country: String }

    static let table: [(String, String, String)] = [
        ("tagesschau", "🇩🇪", "DE"), ("ZDF", "🇩🇪", "DE"), ("Deutsche Welle", "🇩🇪", "DE"), ("DW", "🇩🇪", "DE"),
        ("Süddeutsche", "🇩🇪", "DE"), ("SPIEGEL", "🇩🇪", "DE"), ("DER SPIEGEL", "🇩🇪", "DE"), ("ZEIT", "🇩🇪", "DE"),
        ("DIE ZEIT", "🇩🇪", "DE"), ("Spektrum", "🇩🇪", "DE"), ("Quarks", "🇩🇪", "DE"), ("Deutschlandfunk", "🇩🇪", "DE"),
        ("BR ", "🇩🇪", "DE"), ("Lage der Nation", "🇩🇪", "DE"), ("ORF", "🇦🇹", "AT"), ("science.ORF", "🇦🇹", "AT"),
        ("Der Standard", "🇦🇹", "AT"), ("Science Busters", "🇦🇹", "AT"), ("BBC", "🇬🇧", "GB"), ("The Guardian", "🇬🇧", "GB"),
        ("Financial Times", "🇬🇧", "GB"), ("The Economist", "🇬🇧", "GB"), ("New York Times", "🇺🇸", "US"),
        ("Washington Post", "🇺🇸", "US"), ("Ars Technica", "🇺🇸", "US"), ("Quanta", "🇺🇸", "US"), ("Smithsonian", "🇺🇸", "US"),
        ("NASA", "🇺🇸", "US"), ("Radiolab", "🇺🇸", "US"), ("Freakonomics", "🇺🇸", "US"), ("Hidden Brain", "🇺🇸", "US"),
        ("Aeon", "🇬🇧", "GB"), ("Our World in Data", "🇬🇧", "GB"), ("The Conversation", "🌐", "INT"),
    ]

    public static func info(_ source: String) -> Info? {
        table.first { source.hasPrefix($0.0) }.map { Info(flag: $0.1, country: $0.2) }
    }
}

/// News sections ("Ressorts") for the News page
public enum Ressort: String, CaseIterable, Sendable {
    case welt = "Welt"
    case europa = "Europa"
    case dach = "Österreich & Deutschland"
    case wirtschaft = "Wirtschaft"
    case wissen = "Wissenschaft & Tech"
    case gesundheit = "Gesundheit"
    case kultur = "Kultur"

    /// From the source's section name first, then the curator's topic, then the outlet's home country
    public static func of(source: String, language: String, topic: String?) -> Ressort {
        let s = source.lowercased()
        func has(_ words: String...) -> Bool { words.contains { s.contains($0) } }
        if has("health", "gesundheit") { return .gesundheit }
        if has("science", "wissen", "technology", "tech", "nasa") { return .wissen }
        if has("business", "wirtschaft", "economy", "economics", "markets", "companies", "finance") { return .wirtschaft }
        if has("culture", "kultur", "arts", "books", "art & design") { return .kultur }
        if has("europe", "europa") { return .europa }
        if has("world", "ausland", "international") { return .welt }
        switch topic {
        case "science", "tech", "math": return .wissen
        case "body": return .gesundheit
        case "culture": return .kultur
        case "geography": return .welt
        default: break
        }
        // general front pages: German-language outlets → home news, others → world
        if let c = Outlets.info(source)?.country, c == "DE" || c == "AT" { return .dach }
        return language == "de" ? .dach : .welt
    }
}

/// "Top-Themen": the same story from several outlets, ranked by how many outlets cover it
public enum StoryClusters {
    public struct Cluster: Identifiable, Sendable {
        public var items: [FeedItem]
        public var id: String { items.first?.id ?? UUID().uuidString }
        public var main: FeedItem { items[0] }
        public var outlets: [String] {
            var seen = Set<String>()
            return items.map { ContrastRanking.outlet($0.sourceName) }.filter { seen.insert($0).inserted }
        }
        public var freshest: Date? { items.compactMap(\.published).max() }
    }

    /// Greedy clustering: same curator subject, or clearly overlapping headlines (shared keywords)
    public static func build(_ items: [FeedItem], labels: [String: ItemLabel], minOutlets: Int = 2, limit: Int = 8) -> [Cluster] {
        var clusters: [(items: [FeedItem], words: Set<String>, subject: String)] = []
        for item in items.sorted(by: { ($0.published ?? .distantPast) > ($1.published ?? .distantPast) }) {
            let words = Contrast.keywords(item.title)
            let subject = labels[item.id].map { Curation.subjectKey($0.subject) } ?? ""
            if let i = clusters.firstIndex(where: { c in
                (!subject.isEmpty && subject.split(separator: " ").count >= 2 && c.subject == subject)
                    || (Contrast.similarity(words, c.words) >= 0.3 && words.intersection(c.words).count >= 2)
            }) {
                clusters[i].items.append(item)   // compare with the lead headline only, so clusters do not drift
            } else {
                clusters.append(([item], words, subject))
            }
        }
        return clusters.map { Cluster(items: $0.items) }
            .filter { $0.outlets.count >= minOutlets }
            .sorted { a, b in
                if a.outlets.count != b.outlets.count { return a.outlets.count > b.outlets.count }
                return (a.freshest ?? .distantPast) > (b.freshest ?? .distantPast)
            }
            .prefix(limit).map { $0 }
    }
}

/// "Heute / Gestern / Älter" for the time view
public enum DayBucket: String, CaseIterable, Sendable {
    case heute = "Heute", gestern = "Gestern", aelter = "Älter"

    public static func of(_ date: Date?, now: Date = Date(), calendar: Calendar = .current) -> DayBucket {
        guard let date else { return .aelter }
        if calendar.isDate(date, inSameDayAs: now) { return .heute }
        if let y = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: y) { return .gestern }
        return .aelter
    }
}
