import Foundation
import Observation

/// „Zum Anhören“: Podcast-Folgen und Vorträge seriöser Redaktionen und Hochschulen, die zu einer Meldung
/// oder einem Lernpaket passen. Rein regelbasiert über Stichwörter. Die App zeigt nur Titel und Beschreibung
/// der Sendung selbst, es wird kein Text erzeugt.
enum Listening {
    enum Kind: String, Codable, Hashable {
        case podcast, vortrag
        var title: String { self == .podcast ? "Podcast" : "Vortrag" }
        var symbol: String { self == .podcast ? "waveform" : "building.columns" }
    }

    struct Show: Codable, Hashable, Identifiable {
        let id: String
        let name: String
        let source: String
        let kind: Kind
        let lang: String
        let feed: URL
    }

    struct File: Codable { let shows: [Show] }

    /// Eine Folge mit vorbereitetem Suchtext (klein geschrieben, in Wörter zerlegt)
    struct Item: Hashable, Identifiable {
        let show: Show
        let episode: Episode
        let titleText: String
        let bodyText: String
        var id: String { show.id + "|" + episode.id }

        init(show: Show, episode: Episode) {
            self.show = show
            self.episode = episode
            titleText = Listening.searchText(episode.title)
            bodyText = Listening.searchText(episode.summary)
        }
    }

    /// Ein Stichwort aus der Meldung oder dem Paket und die Wortanfänge, an denen man es erkennt
    struct Keyword: Hashable {
        let label: String
        let triggers: [String]
        let weight: Int
    }

    struct Match: Hashable, Identifiable {
        let item: Item
        /// Warum die Folge passt (z. B. „Inflation · Österreich“)
        let reason: String
        let score: Int
        var id: String { item.id }
    }

    static let bundled: [Show] = {
        guard let url = Bundle.main.url(forResource: "hoeren", withExtension: "json", subdirectory: "data"),
              let data = try? Data(contentsOf: url),
              let f = try? JSONDecoder().decode(File.self, from: data) else { return [] }
        return f.shows
    }()

    /// Alle Sendungen: die Liste aus hoeren.json plus alle Podcasts aus dem Lernkatalog
    static func shows(bundled: [Show] = bundled, catalog: LearningCatalog = .shared) -> [Show] {
        var out = bundled
        var feeds = Set(out.map(\.feed))
        for r in catalog.allResources where r.kind == .podcast {
            guard let f = r.feed, feeds.insert(f).inserted else { continue }
            out.append(Show(id: r.id, name: r.title, source: r.source, kind: .podcast, lang: r.lang, feed: f))
        }
        return out
    }

    static func searchText(_ s: String) -> String { " " + Geo.tokens(s).joined(separator: " ") + " " }

    /// Wörter, die zu häufig sind, um eine Folge sicher zuzuordnen
    static let commonWords: Set<String> = [
        "regierung", "menschen", "millionen", "milliarden", "prozent", "deutschen", "österreich", "politik", "zukunft",
        "nachrichten", "aktuelle", "weitere", "zwischen", "streit", "wieder", "angeblich", "offenbar", "erstmals",
        "government", "people", "million", "billion", "percent", "between", "another", "report", "reports", "according",
    ]

    /// Seltene Wörter (Namen, Fachbegriffe): lang genug, kein Füllwort. Lange Wörter zählen ab ihrem Anfang,
    /// damit „Halbleiterherstellung“ auch „Halbleiter“ findet.
    static func distinctive(_ text: String, minLength: Int = 7, limit: Int = 4) -> [Keyword] {
        var seen = Set<String>()
        let words = text.components(separatedBy: CharacterSet.letters.inverted)
            .filter { w in
                let l = w.lowercased()
                return w.count >= minLength && !Clusterer.stopwords.contains(l) && !commonWords.contains(l) && seen.insert(l).inserted
            }
            .sorted { $0.count > $1.count }
            .prefix(limit)
        return words.map { w in
            let l = w.lowercased()
            return Keyword(label: w, triggers: [l.count >= 10 ? String(l.prefix(8)) : l], weight: 2)
        }
    }

    /// Stichwörter zu einer Meldung: Begriffe, Länder, seltene Wörter aus dem Titel
    static func keywords(title: String, summary: String = "", countries: [String] = []) -> [Keyword] {
        var out: [Keyword] = []
        func add(_ k: Keyword) { if !out.contains(where: { $0.label == k.label }) { out.append(k) } }
        for c in Background.concepts(in: title) { add(Keyword(label: c.label, triggers: c.triggers, weight: 3)) }
        for c in Background.concepts(in: summary) { add(Keyword(label: c.label, triggers: c.triggers, weight: 2)) }
        for id in countries.prefix(3) {
            if let c = Geo.byID[id] { add(Keyword(label: c.name, triggers: c.keys, weight: 3)) }
        }
        for k in distinctive(title) { add(k) }
        return out
    }

    /// Stichwörter zu einem Lernpaket: der Titel ist das Thema, die Schritte ergänzen
    static func keywords(pack: Pack) -> [Keyword] {
        var out: [Keyword] = []
        func add(_ k: Keyword) { if !out.contains(where: { $0.label.lowercased() == k.label.lowercased() }) { out.append(k) } }
        let title = Geo.tokens(pack.title).joined(separator: " ")
        if title.contains(" ") { add(Keyword(label: pack.title, triggers: [title], weight: 4)) }
        for k in distinctive(pack.title, minLength: 5) { add(Keyword(label: k.label, triggers: k.triggers, weight: 4)) }
        let steps = pack.steps.map(\.title).joined(separator: " · ")
        for c in Background.concepts(in: pack.title + " " + steps) { add(Keyword(label: c.label, triggers: c.triggers, weight: 2)) }
        for k in distinctive(steps, limit: 6) { add(k) }
        return out
    }

    /// Passende Folgen, beste zuerst. Ein Treffer im Folgentitel zählt doppelt. Eine Folge muss entweder zu
    /// zwei Stichwörtern passen oder sehr deutlich zu einem, sonst wird sie nicht gezeigt.
    /// Mit `recentTo` (bei Meldungen) zählen neue Folgen mehr: bis 45 Tage +3, bis ein Jahr +1.
    static func matches(_ keywords: [Keyword], in items: [Item], limit: Int = 4, perShow: Int = 2, recentTo: Date? = nil) -> [Match] {
        guard !keywords.isEmpty else { return [] }
        var out: [Match] = []
        for item in items {
            // Sammeltitel mit vielen Themen („Merz, Israel, Papstwahl …“) zählen wie eine Beschreibung
            let longTitle = item.episode.title.count > 110
            var score = 0
            var hits: [(Int, String)] = []
            for k in keywords {
                let inTitle = k.triggers.contains { item.titleText.contains(" " + $0) }
                let inBody = !inTitle && k.triggers.contains { item.bodyText.contains(" " + $0) }
                guard inTitle || inBody else { continue }
                let s = inTitle && !longTitle ? k.weight * 2 : k.weight
                score += s
                hits.append((s, k.label))
            }
            guard (hits.count >= 2 && score >= 6) || score >= 8 else { continue }
            if let now = recentTo {
                let age = now.timeIntervalSince(item.episode.published)
                score += age < 45 * 86400 ? 3 : age < 365 * 86400 ? 1 : 0
            }
            let reason = hits.sorted { $0.0 > $1.0 }.prefix(2).map(\.1).joined(separator: " · ")
            out.append(Match(item: item, reason: reason, score: score))
        }
        var count: [String: Int] = [:]
        return out
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.item.episode.published > $1.item.episode.published }
            .filter { m in
                count[m.item.show.id, default: 0] += 1
                return count[m.item.show.id]! <= perShow
            }
            .prefix(limit).map { $0 }
    }
}

/// Lädt die Folgen aller Sendungen einmal und hält sie einige Stunden vor.
@MainActor @Observable
final class ListeningStore {
    static let shared = ListeningStore()

    private(set) var items: [Listening.Item] = []
    private(set) var loading = false
    private var loadedAt: Date?

    var loaded: Bool { loadedAt != nil }

    func loadIfNeeded(now: Date = .now) async {
        if let t = loadedAt, now.timeIntervalSince(t) < 3 * 3600 { return }
        guard !loading else { return }
        loading = true
        defer { loading = false }
        let shows = Listening.shows()
        let all = await withTaskGroup(of: [Listening.Item].self) { group in
            for s in shows {
                group.addTask { await PodcastLoader.episodes(s.feed).prefix(200).map { Listening.Item(show: s, episode: $0) } }
            }
            var out: [Listening.Item] = []
            for await x in group { out += x }
            return out
        }
        items = all
        loadedAt = now
    }
}
