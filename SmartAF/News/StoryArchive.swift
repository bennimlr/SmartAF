import Foundation
import Observation

/// Story-Verlauf: merkt sich vergangene Meldungen (Titel, Medium, Link, Stichwörter) für 30 Tage,
/// damit eine neue Meldung ihre Vorgeschichte zeigen kann, auch wenn die alten Berichte längst aus den Feeds verschwunden sind.
/// Zuordnung über gemeinsame seltene Stichwörter im Titel, keine KI.
@MainActor @Observable
final class StoryArchive {
    struct Record: Codable, Hashable, Identifiable {
        var id: String
        var title: String
        var link: URL
        var outletID: String
        var first: Date
        var last: Date
        var outlets: Int
        var keywords: [String]
        /// Einige Berichts-IDs, um dieselbe Meldung bei späteren Ladevorgängen wiederzuerkennen
        var articleIDs: [String]
    }

    static let shared = StoryArchive()
    static let keepDays: Double = 30
    static let maxRecords = 8000

    private(set) var records: [String: Record] = [:]
    /// In wie vielen Meldungen ein Stichwort vorkommt (für die Seltenheit)
    private var df: [String: Int] = [:]
    private var byArticle: [String: String] = [:]
    private let url: URL?

    init(url: URL? = StoryArchive.defaultURL) {
        self.url = url
        if let url, let data = try? Data(contentsOf: url) {
            let dec = JSONDecoder(); dec.dateDecodingStrategy = .secondsSince1970
            if let list = try? dec.decode([Record].self, from: data) { load(list) }
        }
    }

    nonisolated static var defaultURL: URL? {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return nil }
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("SmartAF", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("verlauf.json")
    }

    private func load(_ list: [Record]) {
        records = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { a, b in a.last > b.last ? a : b })
        reindex()
    }

    private func reindex() {
        df = [:]; byArticle = [:]
        for r in records.values {
            for k in r.keywords { df[k, default: 0] += 1 }
            for a in r.articleIDs { byArticle[a] = r.id }
        }
    }

    /// Nach jedem Laden der Feeds: aktuelle Meldungen aufnehmen bzw. aktualisieren, Altes entfernen
    func record(_ stories: [Story], now: Date = .now) {
        for s in stories {
            let existing = s.articles.lazy.compactMap { self.byArticle[$0.id] }.first
            let key = existing ?? s.id
            var r = records[key] ?? Record(id: key, title: s.lead.title, link: s.lead.link, outletID: s.lead.outletID,
                                           first: s.first, last: s.latest, outlets: 0, keywords: [], articleIDs: [])
            r.title = s.lead.title; r.link = s.lead.link; r.outletID = s.lead.outletID
            r.first = min(r.first, s.first); r.last = max(r.last, s.latest)
            r.outlets = max(r.outlets, s.outletIDs.count)
            r.keywords = Array(Self.core(s)).sorted()
            r.articleIDs = Array(Set(r.articleIDs + s.articles.prefix(5).map(\.id))).sorted().suffix(8)
            records[key] = r
        }
        let cutoff = now.addingTimeInterval(-Self.keepDays * 86400)
        records = records.filter { $0.value.last >= cutoff }
        if records.count > Self.maxRecords {
            let keep = records.values.sorted { $0.last > $1.last }.prefix(Self.maxRecords)
            records = Dictionary(uniqueKeysWithValues: keep.map { ($0.id, $0) })
        }
        reindex()
        save()
    }

    private func save() {
        guard let url else { return }
        let list = Array(records.values)
        Task.detached(priority: .utility) {
            let enc = JSONEncoder(); enc.dateEncodingStrategy = .secondsSince1970
            if let data = try? enc.encode(list) { try? data.write(to: url, options: .atomic) }
        }
    }

    /// Frühere Meldungen zum selben Thema, neueste zuerst
    func history(for story: Story, limit: Int = 12) -> [Record] {
        Self.history(for: story, records: Array(records.values), df: df, limit: limit)
    }

    /// Stichwörter, die die Meldung ausmachen: bei mehreren Berichten die, die in mindestens zwei Titeln stehen
    nonisolated static func core(_ s: Story) -> Set<String> {
        let sets = s.articles.prefix(12).map { Clusterer.keywords($0.title) }
        guard sets.count >= 2 else { return sets.first ?? [] }
        var count: [String: Int] = [:]
        for set in sets { for k in set { count[k, default: 0] += 1 } }
        let shared = Set(count.filter { $0.value >= 2 }.keys)
        return shared.count >= 2 ? shared : Clusterer.keywords(s.lead.title)
    }

    nonisolated static func history(for story: Story, records: [Record], df: [String: Int], limit: Int) -> [Record] {
        let core = core(story)
        guard core.count >= 2 else { return [] }
        let own = Set(story.articles.map(\.id))
        let n = Double(max(records.count, 50))
        // Stichwort gilt als selten, wenn es in höchstens 1,5 % der Meldungen vorkommt
        let rare = max(3, Int(n * 0.015))
        let before = story.first.addingTimeInterval(-3 * 3600)
        var scored: [(Record, Double)] = []
        for r in records where r.first < before && own.isDisjoint(with: r.articleIDs) {
            let shared = core.intersection(r.keywords)
            guard shared.count >= 2 else { continue }
            let rareShared = shared.filter { (df[$0] ?? 1) <= rare }
            guard !rareShared.isEmpty else { continue }
            let score = shared.reduce(0.0) { $0 + log(n / Double(max(1, df[$1] ?? 1))) }
            let ratio = Double(shared.count) / Double(max(1, min(core.count, r.keywords.count)))
            // Zwei zufällig gleiche Wörter in einem langen Titel („giant“, „demand“) reichen nicht: auch der Anteil muss passen
            guard (score >= 6 && ratio >= 0.3) || ratio >= 0.6 else { continue }
            scored.append((r, score))
        }
        // Höchstens zwei Einträge pro Tag (die passendsten), dann zeitlich absteigend
        let cal = Calendar.current
        var perDay: [Date: Int] = [:]
        var out: [Record] = []
        for (r, _) in scored.sorted(by: { $0.1 > $1.1 }) {
            let day = cal.startOfDay(for: r.first)
            guard perDay[day, default: 0] < 2 else { continue }
            perDay[day, default: 0] += 1
            out.append(r)
        }
        return Array(out.sorted { $0.first > $1.first }.prefix(limit))
    }
}
