import Foundation

enum ResourceKind: String, Codable, CaseIterable, Identifiable {
    case artikel, video, podcast, doku, kurs, website
    var id: String { rawValue }
    var title: String {
        switch self {
        case .artikel: "Artikel"
        case .video: "Video"
        case .podcast: "Podcast"
        case .doku: "Doku"
        case .kurs: "Kurs"
        case .website: "Website"
        }
    }
    var symbol: String {
        switch self {
        case .artikel: "doc.text"
        case .video: "play.rectangle"
        case .podcast: "waveform"
        case .doku: "film"
        case .kurs: "graduationcap"
        case .website: "globe"
        }
    }
}

/// Eine Lernquelle: immer von einer seriösen Stelle, nie von KI geschrieben.
struct Resource: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let source: String
    let kind: ResourceKind
    let url: URL
    let lang: String
    let tags: [String]
    let feed: URL?
    let free: Bool?
    /// Unterthema innerhalb der Kategorie (z. B. „Antike & Mittelalter“)
    var topic: String? = nil

    /// Wie die Quelle in der App geöffnet wird
    var target: ReaderTarget {
        if let feed { return ReaderTarget(url: feed, title: title, source: source, kind: .feed) }
        return ReaderTarget(url: url, title: title, source: source)
    }
}

struct LearnCategory: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let symbol: String
    let color: String
    var resources: [Resource]
}

struct OnThisDaySource: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let feed: URL
}

struct Lookup: Codable, Hashable {
    let name: String
    let url: String
    func url(for query: String) -> URL? {
        URL(string: url.replacingOccurrences(of: "{q}", with: query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query))
    }
}

struct LearningCatalog: Codable {
    var categories: [LearnCategory]
    let onThisDay: [OnThisDaySource]
    let lookup: [Lookup]

    static func load(bundle: Bundle = .main) throws -> LearningCatalog {
        guard let url = bundle.url(forResource: "learning", withExtension: "json", subdirectory: "data")
            ?? bundle.url(forResource: "learning", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "data/learning.json"])
        }
        return try JSONDecoder().decode(LearningCatalog.self, from: Data(contentsOf: url))
    }

    static let shared: LearningCatalog = (try? load()) ?? LearningCatalog(categories: [], onThisDay: [], lookup: [])

    var allResources: [Resource] { categories.flatMap(\.resources) }

    /// Suche über alle Lernquellen (Titel, Quelle, Unterthema, Schlagwörter)
    func search(_ query: String) -> [Resource] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        return allResources.filter { r in
            let hay = ([r.title, r.source, r.topic ?? "", category(of: r)?.title ?? ""] + r.tags).joined(separator: " ").lowercased()
            return words.allSatisfy { hay.contains($0) }
        }
    }

    func category(of r: Resource) -> LearnCategory? { categories.first { $0.resources.contains(r) } }

    /// Lernquellen, die zu einer Meldung passen (über Schlagwörter und Länder)
    func related(to story: Story, countries: [String], limit: Int = 4) -> [Resource] {
        let words = Set(Geo.tokens(story.articles.prefix(4).map(\.title).joined(separator: " ")))
        let names = Set(countries.compactMap { Geo.byID[$0]?.name.lowercased() } + countries.map { $0.lowercased() })
        let scored: [(Resource, Int)] = allResources.compactMap { r in
            let s = r.tags.reduce(0) { acc, t in
                acc + (names.contains(t) ? 2 : 0) + (words.contains { $0.hasPrefix(t) } ? 1 : 0)
            }
            return s > 0 ? (r, s) : nil
        }
        return scored.sorted { $0.1 > $1.1 }.prefix(limit).map(\.0)
    }

    /// Täglich wechselnde Auswahl (gleich für den ganzen Tag)
    func daily(_ count: Int, date: Date = .now) -> [Resource] {
        let all = allResources
        guard !all.isEmpty else { return [] }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: date) ?? 0
        return (0..<min(count, all.count)).map { all[(day * 7 + $0 * 13) % all.count] }
    }
}

/// Eine Podcast-Folge
struct Episode: Identifiable, Hashable {
    let id: String
    let title: String
    let summary: String
    let published: Date
    let audio: URL?
    let transcript: URL?
    let link: URL?
    let image: URL?

    func target(show: String) -> ReaderTarget? {
        guard let audio else { return link.map { ReaderTarget(url: $0, title: title, source: show) } }
        return ReaderTarget(url: audio, title: title, source: show, kind: .audio, transcriptURL: transcript)
    }
}

enum PodcastLoader {
    static func episodes(_ feed: URL) async -> [Episode] {
        var req = URLRequest(url: feed, timeoutInterval: 12)
        req.setValue("Mozilla/5.0 (Macintosh) SmartAF/1.0", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: req) else { return [] }
        return episodes(from: FeedParser.parse(data))
    }

    static func episodes(from entries: [FeedParser.Entry]) -> [Episode] {
        entries.compactMap { e in
            let title = Plain.plain(e.title, limit: 300)
            guard !title.isEmpty else { return nil }
            return Episode(id: e.audio ?? e.link + title, title: title, summary: Plain.plain(e.summary, limit: 400),
                           published: e.date ?? .distantPast, audio: e.audio.flatMap(URL.init(string:)),
                           transcript: e.transcript.flatMap(URL.init(string:)), link: URL(string: e.link), image: e.image.flatMap(URL.init(string:)))
        }
        .sorted { $0.published > $1.published }
    }

    /// „An diesem Tag“: Folge von heute, sonst die neueste
    static func today(_ episodes: [Episode], now: Date = .now, calendar: Calendar = .current) -> Episode? {
        episodes.first { calendar.isDate($0.published, inSameDayAs: now) } ?? episodes.first
    }
}
