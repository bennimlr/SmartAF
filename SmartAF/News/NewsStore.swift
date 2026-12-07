import Foundation
import Observation

/// Hält alle Meldungen. Zeigt beim Start sofort den gespeicherten Stand und lädt im Hintergrund nach.
@MainActor @Observable
final class NewsStore {
    enum Phase: Equatable { case idle, loading, failed }

    private(set) var stories: [Story] = []
    /// Länder je Meldung (für Filter)
    private(set) var info: [String: StoryInfo] = [:]
    private(set) var articleCount = 0
    private(set) var updated: Date?
    private(set) var phase: Phase = .idle
    private(set) var failedFeeds: [String] = []

    let catalog: Catalog
    private var cache: ArticleCache
    private var loader: FeedLoader
    private var articles: [Article] = []
    private var autoRefresh: Task<Void, Never>?
    let sorter = TopicSorter()
    private var sorting: Task<Void, Never>?
    /// Wie viele Meldungen Apple Intelligence einsortiert hat (für die Einstellungen)
    private(set) var sortedCount = 0

    /// Story-Verlauf (in Tests aus)
    var archive: StoryArchive? = StoryArchive.shared

    /// Zusätzliche Feeds aus Lernpaketen
    var extraFeeds: () -> [Feed] = { [] }

    /// Alle Feeds: feste Liste plus Pakete (ohne doppelte Adressen)
    var allFeeds: [Feed] {
        let known = Set(catalog.feeds.map(\.url))
        return catalog.feeds + extraFeeds().filter { !known.contains($0.url) }
    }

    /// Auswahl der Medien aus den Einstellungen (in Tests aus)
    var sources: SourceSettings? = SourceSettings.shared

    /// Feeds der eingeschalteten Medien
    var activeFeeds: [Feed] {
        guard let sources else { return allFeeds }
        return allFeeds.filter { sources.shows($0.outlet, catalog: catalog) }
    }

    /// Nach einer Änderung in der Quellenauswahl: sofort neu zusammenstellen, dann neu eingeschaltete Medien laden
    func sourcesChanged() async {
        await apply(articles, updated: updated ?? .now)
        reload?.cancel()
        // kurz warten, damit mehrere Klicks hintereinander nur ein Nachladen auslösen
        reload = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            await self?.refresh()
        }
    }
    private var reload: Task<Void, Never>?

    /// Name eines Mediums, auch für Paket-Feeds
    func outletName(_ id: String) -> String { catalog.outlet(id)?.name ?? "Weitere Quelle" }

    init(catalog: Catalog = .shared, cache: ArticleCache = ArticleCache(), loader: FeedLoader = FeedLoader()) {
        self.catalog = catalog
        self.cache = cache
        self.loader = loader
    }

    /// Einmal beim Start aufrufen.
    func start() async {
        if let snap = cache.read() {
            await apply(snap.articles, updated: snap.saved)
        }
        await refresh()
        autoRefresh?.cancel()
        autoRefresh = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10 * 60))
                await self?.refresh()
            }
        }
    }

    /// Im Hintergrund Meldungen ohne Rubrik einsortieren lassen
    private func startSorting() {
        sorting?.cancel()
        let list = stories
        sorting = Task(priority: .background) { [weak self] in
            guard let self else { return }
            let found = await self.sorter.sort(list)
            guard !Task.isCancelled, !found.isEmpty else { return }
            for (id, t) in found { self.info[id]?.sortedTopic = t }
            self.sortedCount = self.info.values.filter { $0.sortedTopic != nil }.count
        }
    }

    func story(_ id: String) -> Story? { stories.first { $0.id == id } }

    /// Top-Meldungen der letzten 24 Stunden, nach Wichtigkeit
    func top(_ filter: NewsFilter, limit: Int = 7, now: Date = .now) -> [Story] {
        Array(filtered(filter).filter { now.timeIntervalSince($0.latest) < 24 * 3600 }
            .sorted { Desk.score($0, now: now) > Desk.score($1, now: now) }.prefix(limit))
    }

    func breaking(now: Date = .now) -> [Story] {
        visible.filter { Desk.isBreaking($0, now: now) }.sorted { $0.first > $1.first }
    }

    /// Meldungen ohne die ausgeblendeten
    var visible: [Story] {
        let hidden = HiddenStories.shared
        return hidden.entries.isEmpty ? stories : stories.filter { !hidden.isHidden($0) }
    }

    func filtered(_ filter: NewsFilter) -> [Story] {
        guard !filter.isEmpty else { return visible }
        let times = ReadingTimeStore.shared
        return visible.filter { story in
            guard Desk.matches(story, info: info[story.id], filter: filter) else { return false }
            guard let l = filter.length else { return true }
            // Passt, wenn einer der Berichte (die ersten drei) so lang ist
            return story.articles.prefix(3).contains { a in times.value(a.link).map(l.contains) ?? false }
        }
        .map { Desk.leading($0, outlet: filter.outlet) }
    }

    /// Medien, die gerade in den Meldungen vorkommen, mit Anzahl der Meldungen (häufigste zuerst)
    func availableOutlets() -> [(outlet: Outlet, count: Int)] {
        var count: [String: Int] = [:]
        for s in visible { for o in s.outletIDs { count[o, default: 0] += 1 } }
        return count.compactMap { id, n in catalog.outlet(id).map { ($0, n) } }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.outlet.name < $1.outlet.name }
    }

    /// Links, deren Lesezeit gemessen werden soll: Hauptbericht der Meldungen, beim Lesezeit-Filter die ersten drei Berichte
    func readingTimeLinks(_ filter: NewsFilter, limit: Int = 60) -> [URL] {
        var f = filter
        let wanted = f.length != nil
        f.length = nil
        return filtered(f).prefix(wanted ? 150 : limit).flatMap { s in wanted ? s.articles.prefix(3).map(\.link) : [s.lead.link] }
    }

    /// Länder, zu denen es gerade Meldungen gibt, häufigste zuerst
    func availableCountries() -> [Country] {
        var count: [String: Int] = [:]
        for i in info.values { for c in i.countries { count[c, default: 0] += 1 } }
        return count.sorted { $0.value > $1.value }.compactMap { Geo.byID[$0.key] }
    }

    func refresh() async {
        guard phase != .loading else { return }
        phase = .loading
        let result = await loader.load(activeFeeds)
        failedFeeds = result.failed.sorted()
        if result.articles.isEmpty {
            phase = .failed
            return
        }
        // Meldungen aus Feeds, die diesmal nicht geantwortet haben, aus dem alten Stand behalten
        let failed = Set(result.failed)
        let kept = articles.filter { failed.contains($0.feedID) }
        let merged = result.articles + kept
        await apply(merged, updated: .now)
        cache.write(merged)
        phase = .idle
    }

    private func apply(_ list: [Article], updated: Date) async {
        let outlets = catalog.outlets
        let catalog = self.catalog
        let shown = sources.map { src in list.filter { src.shows($0.outletID, catalog: catalog) } } ?? list
        let (stories, info) = await Task.detached(priority: .userInitiated) {
            let s = Clusterer.stories(from: shown, trust: { outlets[$0]?.trust ?? 0 })
            let i = Dictionary(uniqueKeysWithValues: s.map { ($0.id, Desk.info(for: $0, catalog: catalog)) })
            return (s, i)
        }.value
        var merged = info
        for s in stories { if let t = sorter.topic(for: s), t != .allgemein { merged[s.id]?.sortedTopic = t } }
        self.info = merged
        sortedCount = merged.values.filter { $0.sortedTopic != nil }.count
        startSorting()
        self.articles = list
        self.articleCount = shown.count
        self.stories = stories
        self.updated = updated
        archive?.record(stories)
    }
}
