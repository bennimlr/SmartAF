import Foundation
import Observation

/// Hält alle Meldungen. Zeigt beim Start sofort den gespeicherten Stand und lädt im Hintergrund nach.
@MainActor @Observable
final class NewsStore {
    enum Phase: Equatable { case idle, loading, failed }

    private(set) var stories: [Story] = []
    private(set) var articleCount = 0
    private(set) var updated: Date?
    private(set) var phase: Phase = .idle
    private(set) var failedFeeds: [String] = []

    let catalog: Catalog
    private var cache: ArticleCache
    private var loader: FeedLoader
    private var articles: [Article] = []
    private var autoRefresh: Task<Void, Never>?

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

    func refresh() async {
        guard phase != .loading else { return }
        phase = .loading
        let result = await loader.load(catalog.feeds)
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
        let stories = await Task.detached(priority: .userInitiated) {
            Clusterer.stories(from: list, trust: { outlets[$0]?.trust ?? 0 })
        }.value
        self.articles = list
        self.articleCount = list.count
        self.stories = stories
        self.updated = updated
    }
}
