import Foundation

/// Politische Einordnung eines Mediums, grob in fünf Stufen.
enum LeaningBucket: Int, CaseIterable, Identifiable, Comparable {
    case links, mitteLinks, mitte, mitteRechts, rechts
    var id: Int { rawValue }
    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    init(_ value: Double) {
        switch value {
        case ..<(-0.5): self = .links
        case ..<(-0.15): self = .mitteLinks
        case ...0.15: self = .mitte
        case ...0.5: self = .mitteRechts
        default: self = .rechts
        }
    }

    var title: String {
        switch self {
        case .links: "Links"
        case .mitteLinks: "Mitte-links"
        case .mitte: "Mitte"
        case .mitteRechts: "Mitte-rechts"
        case .rechts: "Rechts"
        }
    }

    /// Grob: links, Mitte, rechts (für „Andere Perspektiven“)
    var side: Int { rawValue < 2 ? -1 : (rawValue > 2 ? 1 : 0) }
}

/// Filter oben in der News-Ansicht.
struct NewsFilter: Equatable {
    var topic: Topic?
    var region: Region?
    var country: String?
    /// Nur Meldungen aus diesen Feeds (Lernpaket)
    var feedIDs: Set<String>?
    var packTitle: String?
    /// Lesezeit des Artikels
    var length: ReadingTime.Length?
    /// Nur Meldungen, über die dieses Medium berichtet (Outlet-ID)
    var outlet: String?

    var isEmpty: Bool { topic == nil && region == nil && country == nil && feedIDs == nil && length == nil && outlet == nil }
}

/// Einordnung einer Meldung: betroffene Länder.
struct StoryInfo: Hashable {
    let countries: [String]
    /// Rubrik, die Apple Intelligence im Hintergrund vergeben hat (nur wenn der Feed keine hatte)
    var sortedTopic: Topic? = nil
    var regions: [Region] { var seen = Set<Region>(); return countries.compactMap { Geo.byID[$0]?.region }.filter { seen.insert($0).inserted } }
}

/// Ordnet, filtert und sucht Gegenperspektiven. Alles regelbasiert, keine KI.
enum Desk {
    static func info(for story: Story, catalog: Catalog) -> StoryInfo {
        let text = story.articles.prefix(6).map { $0.title + " " + $0.summary }.joined(separator: " ")
        var found = Geo.countries(in: text)
        if found.isEmpty, story.lead.scope != .international,
           let home = catalog.outlet(story.lead.outletID)?.country, Geo.byID[home] != nil,
           story.articles.allSatisfy({ catalog.outlet($0.outletID)?.country == home }) {
            // Inlandsmeldung ohne Ortsangabe: Land des Mediums
            found = [home]
        }
        return StoryInfo(countries: Array(found.prefix(3)))
    }

    /// Wichtigkeit: wie viele Medien berichten, wie frisch ist es, ist es eine Eilmeldung.
    static func score(_ story: Story, now: Date) -> Double {
        let age = max(0, now.timeIntervalSince(story.latest)) / 3600
        let outlets = Double(story.outletIDs.count)
        let breaking = story.articles.contains(where: \.isBreaking) && age < 3 ? 2.0 : 0
        return (pow(outlets, 1.4) + breaking) * exp(-age / 12)
    }

    static func matches(_ story: Story, info: StoryInfo?, filter: NewsFilter) -> Bool {
        if let t = filter.topic, story.topic != t, info?.sortedTopic != t, !story.articles.contains(where: { $0.topic == t }) { return false }
        if let c = filter.country, !(info?.countries.contains(c) ?? false) { return false }
        if let r = filter.region, !(info?.regions.contains(r) ?? false) { return false }
        if let f = filter.feedIDs, !story.articles.contains(where: { f.contains($0.feedID) }) { return false }
        if let o = filter.outlet, !story.articles.contains(where: { $0.outletID == o }) { return false }
        return true
    }

    /// Beim Zeitungsfilter steht der Bericht dieses Mediums vorne, damit Liste und Karte seine Schlagzeile zeigen
    static func leading(_ story: Story, outlet: String?) -> Story {
        guard let o = outlet, story.lead.outletID != o else { return story }
        let mine = story.articles.filter { $0.outletID == o }
        guard !mine.isEmpty else { return story }
        return Story(id: story.id, articles: mine + story.articles.filter { $0.outletID != o })
    }

    /// Eilmeldungen: als Eilmeldung markiert oder von vielen Medien gleichzeitig in den letzten 2 Stunden.
    static func isBreaking(_ story: Story, now: Date) -> Bool {
        let fresh = now.timeIntervalSince(story.first) < 2 * 3600
        return fresh && (story.articles.contains(where: \.isBreaking) || story.outletIDs.count >= 5)
    }

    /// Berichte aus anderen Lagern: zuerst aus derselben Meldung, sonst ähnliche Meldungen aus den letzten 2 Tagen.
    static func perspectives(for story: Story, in all: [Story], catalog: Catalog) -> [LeaningBucket: [Article]] {
        func bucket(_ a: Article) -> LeaningBucket? { catalog.outlet(a.outletID)?.leaning.map { LeaningBucket($0.value) } }
        var result: [LeaningBucket: [Article]] = [:]
        var seenOutlets = Set<String>()
        func add(_ a: Article) {
            guard let b = bucket(a), seenOutlets.insert(a.outletID).inserted else { return }
            result[b, default: []].append(a)
        }
        story.articles.forEach(add)
        let sides = Set(result.keys.map(\.side))
        if sides.count < 3 {
            let key = Clusterer.keywords(story.lead.title)
            for other in all where other.id != story.id && abs(other.latest.timeIntervalSince(story.latest)) < 48 * 3600 {
                for a in other.articles {
                    guard let b = bucket(a), !sides.contains(b.side) else { continue }
                    if Clusterer.keywords(a.title).intersection(key).count >= 2 { add(a) }
                }
            }
        }
        return result
    }
}
