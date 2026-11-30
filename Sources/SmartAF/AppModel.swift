import Foundation
import Observation
import SmartAFCore

enum Page: Hashable {
    case today, review, topic(String), allCards, myList, highlights, inbox, news, reader, video, glossary, settings, briefing, graph, recap, contrast, library, allNews, markets

    init?(launchArgument s: String) {
        switch s {
        case "today": self = .today
        case "review": self = .review
        case "inbox": self = .inbox
        case "news": self = .news
        case "list": self = .myList
        case "highlights": self = .highlights
        case "cards": self = .allCards
        case "glossary": self = .glossary
        case "settings": self = .settings
        case "briefing": self = .briefing
        case "graph": self = .graph
        case "recap": self = .recap
        case "library": self = .library
        case "allnews": self = .allNews
        case "markets": self = .markets
        default:
            guard s.hasPrefix("topic:") else { return nil }
            self = .topic(String(s.dropFirst(6)))
        }
    }
}

/// What a new highlight refers to (opens the note sheet)
struct HighlightRequest: Identifiable {
    let id = UUID()
    var itemId: String
    var itemTitle: String
    var source: String
    var url: String
    var format: ItemFormat
    var quote: String
    var timestamp: Double?
}

enum SyncState: Equatable {
    case offline, syncing, synced(Date), error(String)
}

/// Settings that only concern this Mac
struct LocalSettings: Codable, Equatable {
    var preferGerman = true
    /// 4 = Wikipedia's 10,000 most important articles, 5 = 50,000 (deeper, still not trivia)
    var depth = 5
    var newPerDay = SRS.defaultNewPerDay
    var dayStart = 4
    var uid: String?
    /// Sort / group items with Apple Intelligence on this Mac (never writes content)
    var useAI = true
    /// Where links open: the in-app browser keeps your logins (e.g. FT) in SmartAF
    var openInApp = OpenInApp.paidOnly
    /// "Nur Lohnendes" in lists
    var onlyWorthwhile = false
    /// New things a day before Heute says "Heute reicht's" (0 = no limit)
    var dailyCap = DailyCap.defaultCap
    /// "Ich habe … Zeit"
    var timeBudget = TimeBudget.any
    /// Daily reminder (off by default) and its hour
    var reminderOn = false
    var reminderHour = 18
    /// Symbol in the menu bar
    var menuBar = true

    enum OpenInApp: String, Codable, CaseIterable { case paidOnly, always, never }

    init() {}

    enum CodingKeys: String, CodingKey { case preferGerman, depth, newPerDay, dayStart, uid, useAI, openInApp, onlyWorthwhile, dailyCap, timeBudget, reminderOn, reminderHour, menuBar }

    /// Lenient, so settings saved by an older version keep their values
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = LocalSettings()
        preferGerman = try c.decodeIfPresent(Bool.self, forKey: .preferGerman) ?? d.preferGerman
        depth = try c.decodeIfPresent(Int.self, forKey: .depth) ?? d.depth
        newPerDay = try c.decodeIfPresent(Int.self, forKey: .newPerDay) ?? d.newPerDay
        dayStart = try c.decodeIfPresent(Int.self, forKey: .dayStart) ?? d.dayStart
        uid = try c.decodeIfPresent(String.self, forKey: .uid)
        useAI = try c.decodeIfPresent(Bool.self, forKey: .useAI) ?? d.useAI
        openInApp = (try? c.decodeIfPresent(OpenInApp.self, forKey: .openInApp)) ?? d.openInApp
        onlyWorthwhile = try c.decodeIfPresent(Bool.self, forKey: .onlyWorthwhile) ?? d.onlyWorthwhile
        dailyCap = try c.decodeIfPresent(Int.self, forKey: .dailyCap) ?? d.dailyCap
        timeBudget = (try? c.decodeIfPresent(TimeBudget.self, forKey: .timeBudget)) ?? d.timeBudget
        reminderOn = try c.decodeIfPresent(Bool.self, forKey: .reminderOn) ?? d.reminderOn
        reminderHour = try c.decodeIfPresent(Int.self, forKey: .reminderHour) ?? d.reminderHour
        menuBar = try c.decodeIfPresent(Bool.self, forKey: .menuBar) ?? d.menuBar
    }
}

enum ItemKind { case videos, articles, podcasts }

struct FetchStatus: Codable, Equatable {
    var lastLoaded: Date?
    var count: Int
    var error: String?
}
enum PaidFilter: String, CaseIterable { case all = "Alle", free = "Gratis", paid = "Abo" }

@MainActor
@Observable
final class AppModel {
    var page: Page = .today
    var cards: [Card] = []
    var progress = LearnProgress()
    var settings = LocalSettings()
    var syncState: SyncState = .offline
    var pending: [PendingGrade] = []
    /// New cards (from highlights) waiting for Firestore while offline
    var pendingCards: [Card] = []
    var featured: FeaturedDay?
    var feedItems: [String: [FeedItem]] = [:]          // source id → items
    var discoveries: [String: ArticleSummary] = [:]    // topic id → current article
    var loadingDiscovery: Set<String> = []
    var discoveryError: [String: String] = [:]
    /// Curator results per item id (sorting only, never shown as text)
    var labels: [String: ItemLabel] = [:]
    var curating = false
    /// YouTube video lengths (video link → seconds), fetched lazily from the watch page
    var videoSeconds: [String: Int] = [:]
    private var fetchingDurations: Set<String> = []
    let player = PodcastPlayer()
    let briefing = BriefingPlayer()
    /// The item the inspector shows
    var selected: LearnItem?
    var selectedFeed: FeedItem?
    var showPalette = false
    /// Kontrast-Modus open in the inspector (⌘⇧K)
    var showContrast = false
    /// Sentence selected with "Gegenargument prüfen" (query for the Kontrast-Modus)
    var contrastQuery: String?
    /// What the reader / video workspace shows
    var open: OpenTarget?
    var previousPage: Page = .today
    /// Seek request for the video workspace (chapters in the left nav)
    var seekRequest: Double?
    var quickFilters: Set<QuickFilter> = Set((UserDefaults.standard.stringArray(forKey: "quickFilters") ?? []).compactMap(QuickFilter.init(rawValue:)))

    private var client: FirestoreClient?
    private var vitalCache: [String: [String]] = [:]   // "5/History" → titles
    private var channelIDs: [String: String] = [:]     // handle → UC…
    private var progressDirty = false
    private var lastFullLoad: Date?

    var isConnected: Bool { client != nil }
    var today: String { DayKey.logicalToday(dayStart: settings.dayStart) }

    init() {
        settings = DiskStore.load(LocalSettings.self, "settings") ?? LocalSettings()
        cards = DiskStore.load([Card].self, "cards") ?? []
        progress = DiskStore.load(LearnProgress.self, "progress") ?? LearnProgress()
        progress.expireNews(today: DayKey.logicalToday(dayStart: settings.dayStart))
        pending = DiskStore.load([PendingGrade].self, "pending") ?? []
        pendingCards = DiskStore.load([Card].self, "pendingcards") ?? []
        vitalCache = (DiskStore.load([String: [String]].self, "vital") ?? [:]).filter { $0.value.count >= 20 }
        channelIDs = Topics.knownChannelIDs.merging(DiskStore.load([String: String].self, "channels") ?? [:]) { _, saved in saved }
        labels = DiskStore.load([String: ItemLabel].self, "curation") ?? [:]
        videoSeconds = DiskStore.load([String: Int].self, "durations") ?? [:]
        fetchStatus = DiskStore.load([String: FetchStatus].self, "fetchstatus") ?? [:]
        feedItems = DiskStore.load([String: [FeedItem]].self, "feeds") ?? [:]
        // the keychain may ask for permission (e.g. after an update) – never block the window for that
        let uid = settings.uid
        Task.detached { [weak self] in
            let token = Keychain.load()
            await MainActor.run {
                guard let self, let token else { return }
                self.makeClient(token: token, uid: uid)
                Task { await self.sync() }
            }
        }
    }

    // MARK: connection

    private func makeClient(token: String, uid: String?) {
        client = FirestoreClient(refreshToken: token, uid: uid, onNewRefreshToken: { Keychain.save($0) })
    }

    func connect(code: String) async -> String? {
        guard let parsed = ConnectCode.parse(code) else { return "Das sieht nicht wie ein Code aus Schicht Habits aus." }
        let c = FirestoreClient(refreshToken: parsed.token, uid: parsed.uid, onNewRefreshToken: { Keychain.save($0) })
        do {
            try await c.signIn()
            Keychain.save(parsed.token)
            client = c
            settings.uid = await c.uid
            saveSettings()
            await sync()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func disconnect() {
        Keychain.delete()
        client = nil
        settings.uid = nil
        saveSettings()
        syncState = .offline
    }

    // MARK: sync

    func sync() async {
        guard let client else { syncState = .offline; return }
        syncState = .syncing
        do {
            try await flushPending()
            let docs = try await client.list("cards")
            let loaded = docs.compactMap { FirestoreValue.typed(Card.self, from: $0) }
            cards = loaded.sorted { ($0.created ?? "") < ($1.created ?? "") }
            DiskStore.save(cards, "cards")
            if let s = try await client.get("tracker/state", fields: ["settings.dayStart"]),
               let ds = (s["settings"] as? [String: Any])?["dayStart"] as? Int {
                settings.dayStart = ds
                saveSettings()
            }
            try await syncProgress()
            syncState = .synced(Date())
            Reminder.update(self)
        } catch {
            syncState = .error(error.localizedDescription)
        }
    }

    private func flushPending() async throws {
        guard let client else { return }
        while let card = pendingCards.first {
            guard let fields = FirestoreValue.plain(card) as? [String: Any] else { pendingCards.removeFirst(); continue }
            try await client.commit([.set(path: "cards/\(card.id)", fields: fields)])
            pendingCards.removeFirst()
            DiskStore.save(pendingCards, "pendingcards")
        }
        guard !pending.isEmpty else { return }
        while let first = pending.first {
            try await client.commit(first.writes)
            pending.removeFirst()
            DiskStore.save(pending, "pending")
        }
    }

    /// tracker/smartaf (the whole copy, as before) plus the small shard documents in smartaf/ (see SyncShards).
    /// Fields written by the phone that this app does not know are kept, nothing is removed from the cloud.
    private func syncProgress() async throws {
        guard let client else { return }
        let remoteText = try await client.get("tracker/smartaf")?["data"] as? String
        let blob = remoteText.flatMap { try? JSONDecoder().decode(LearnProgress.self, from: Data($0.utf8)) }
        var shards: [String: String] = [:]
        for doc in try await client.list(SyncShards.collection) {
            if let id = doc["id"] as? String, SyncShards.isShard(id), let data = doc["data"] as? String { shards[id] = data }
        }
        let remote = SyncShards.apply(shards, to: blob ?? LearnProgress())
        var merged = progress.merged(with: remote)
        merged.expireNews(today: today)
        if merged != progress { progress = merged; DiskStore.save(progress, "progress") }

        let now = Date().timeIntervalSince1970 * 1000
        var writes: [FirestoreWrite] = SyncShards.changes(merged, remote: shards).map { id, data in
            .set(path: "\(SyncShards.collection)/\(id)", fields: ["data": data, "updatedAt": now, "app": "SmartAF macOS"])
        }
        if blob == nil || merged != blob || progressDirty {
            let data = SyncShards.preservingUnknown(try JSONEncoder().encode(merged), remote: remoteText)
            writes.append(.update(path: "tracker/smartaf", fields: ["data": String(data: data, encoding: .utf8) ?? "{}", "app": "SmartAF macOS"], mask: ["data", "app"]))
        }
        // a commit takes at most 500 writes; there are at most 33 here
        if !writes.isEmpty { try await client.commit(writes) }
        progressDirty = false
    }

    func setPinned(_ item: LearnItem, _ on: Bool) {
        progress.setPinned(item, on, day: today)
        pushProgressSoon()
    }

    func isPinned(_ id: String) -> Bool { progress.items[id]?.pinned ?? false }

    private func pushProgressSoon() {
        progressDirty = true
        DiskStore.save(progress, "progress")
        guard client != nil else { return }
        Task { try? await syncProgress() }
    }

    // MARK: reviewing

    func queue(categories: Set<String>? = nil) -> SRS.Queue {
        SRS.buildQueue(cards, today: today, newLimit: settings.newPerDay, categories: categories)
    }

    func card(_ id: String) -> Card? { cards.first { $0.id == id } }

    func grade(_ card: Card, _ grade: Grade) {
        let day = today
        let updated = SRS.graded(card, grade: grade, today: day)
        if let i = cards.firstIndex(where: { $0.id == card.id }) { cards[i] = updated }
        DiskStore.save(cards, "cards")
        pending.append(PendingGrade(before: card, after: updated, grade: grade, day: day))
        DiskStore.save(pending, "pending")
        Task {
            do { try await flushPending() } catch { syncState = .error("Offline – \(pending.count) Antworten werden später übertragen.") }
        }
    }

    func preview(_ card: Card, _ grade: Grade) -> Int {
        SRS.nextReview(card.review, grade: grade, today: today).interval
    }

    /// Put something into the Schicht Habits inbox, where it becomes a card in the next inbox round.
    func saveToInbox(text: String, url: String, isVideo: Bool) async -> Bool {
        guard let client else { return false }
        let id = String(UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "").prefix(8))
        let item: [String: Any] = ["id": id, "text": text, "url": url, "source": isVideo ? "yt" : "other",
                                   "created": today, "createdAt": Int(Date().timeIntervalSince1970 * 1000)]
        do { try await client.commit([.set(path: "inbox/\(id)", fields: item)]); return true } catch { return false }
    }

    // MARK: learning content

    func markDone(_ id: String) {
        progress.markDone(id, day: today)
        pushProgressSoon()
    }

    func isDone(_ id: String) -> Bool { progress.done[id] != nil }

    // MARK: items and states (Meine Liste)

    func status(_ id: String) -> ItemStatus { progress.status(id) }

    func learnItem(_ f: FeedItem) -> LearnItem {
        progress.items[f.id] ?? LearnItem.from(f, topicId: topicOf(f)?.id, day: today, videoSeconds: videoSeconds[f.link])
    }

    // MARK: time budget

    func minutes(_ f: FeedItem) -> (minutes: Int, estimated: Bool)? { Durations.minutes(f, videoSeconds: videoSeconds[f.link]) }

    func fits(_ f: FeedItem, _ budget: TimeBudget) -> Bool { budget.fits(minutes(f)?.minutes) }

    /// Fetches missing video lengths (a few at a time) so the time filter can include videos
    func loadDurations(for items: [FeedItem]) {
        let missing = items.filter { $0.isVideo && $0.duration == nil && videoSeconds[$0.link] == nil && !fetchingDurations.contains($0.link) }.prefix(40)
        guard !missing.isEmpty else { return }
        for m in missing { fetchingDurations.insert(m.link) }
        Task {
            await withTaskGroup(of: (String, Int?).self) { group in
                var running = 0
                for item in missing {
                    if running >= 4, let (link, sec) = await group.next() { if let sec { videoSeconds[link] = sec }; running -= 1 }
                    group.addTask { (item.link, await Self.fetchVideoSeconds(item.link)) }
                    running += 1
                }
                for await (link, sec) in group { if let sec { videoSeconds[link] = sec } }
            }
            DiskStore.save(videoSeconds, "durations")
        }
    }

    nonisolated static func fetchVideoSeconds(_ link: String) async -> Int? {
        guard let url = URL(string: link) else { return nil }
        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
        req.setValue("CONSENT=YES+1", forHTTPHeaderField: "Cookie")
        guard let (data, _) = try? await URLSession.shared.data(for: req), let html = String(data: data, encoding: .utf8) else { return nil }
        return Durations.youtubeSeconds(fromPage: html)
    }

    func learnItem(_ a: ArticleSummary, topic: Topic?) -> LearnItem {
        progress.items["wiki:\(a.enTitle)"] ?? LearnItem.from(a, topicId: topic?.id, day: today)
    }

    func setStatus(_ item: LearnItem, _ status: ItemStatus) {
        // news is read, not learned: it does not count towards "Heute gelernt"
        if status == .done && isNewsItem(item) { progress.markRead(item, day: today); pushProgressSoon(); return }
        progress.setStatus(item, status, day: today)
        pushProgressSoon()
    }

    /// Opening something puts it "in Arbeit" (unless it is already done)
    func started(_ item: LearnItem) {
        let s = status(item.id)
        guard s != .done && s != .inProgress else { return }
        setStatus(item, .inProgress)
    }

    func setProgress(_ id: String, _ value: Double) {
        progress.setProgress(id, value)
        progressDirty = true
        DiskStore.save(progress, "progress")
    }

    // MARK: reader texts and hidden elements

    /// Keeps the article text locally (for highlights) and updates the reading time of the item
    func saveText(_ text: String, for id: String) {
        TextCache.save(text, id: id)
        if var it = progress.items[id] {
            it.durationMinutes = ReadingTime.minutes(text: text)
            it.updatedAt = Date().timeIntervalSince1970 * 1000
            progress.items[id] = it
            pushProgressSoon()
        }
    }

    func hide(_ selector: String, site: String) {
        progress.hiddenSelectors = HiddenElements.adding(selector, site: site, to: progress.hiddenSelectors)
        progress.updatedAt = Date().timeIntervalSince1970 * 1000
        pushProgressSoon()
    }

    /// nil = all of the site
    func unhide(_ selector: String?, site: String) {
        progress.hiddenSelectors = HiddenElements.removing(selector, site: site, from: progress.hiddenSelectors)
        progress.updatedAt = Date().timeIntervalSince1970 * 1000
        pushProgressSoon()
    }

    // MARK: highlights

    func highlights(for itemId: String) -> [Highlight] {
        progress.highlights.values.filter { $0.itemId == itemId && !$0.deleted }.sorted { ($0.timestamp ?? 0, $0.updatedAt) < ($1.timestamp ?? 0, $1.updatedAt) }
    }

    /// Text the quote must appear in: reader text or transcript of the item (local cache)
    /// The reader text, plus for PDFs the raw page text (a selection in the page view keeps the PDF's own line breaks and hyphens)
    func sourceText(for itemId: String) -> String? {
        guard let text = TextCache.load(itemId) else { return TextCache.load(itemId, kind: "pdfraw") }
        return TextCache.load(itemId, kind: "pdfraw").map { text + "\n" + $0 } ?? text
    }

    /// Saves a highlight if the note is there and the quote is verbatim; returns the problem otherwise
    func addHighlight(_ r: HighlightRequest, note: String) -> String? {
        if let p = Highlights.problem(quote: r.quote, note: note, timestamp: r.timestamp, sourceText: sourceText(for: r.itemId)) { return p }
        let topic = progress.items[r.itemId]?.topicId
        let h = Highlight(itemId: r.itemId, itemTitle: r.itemTitle, source: r.source, url: r.url, format: r.format,
                          quote: Highlights.normalized(r.quote), note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                          timestamp: r.timestamp, topicId: topic, created: today)
        progress.highlights[h.id] = h
        progress.highlights = Highlights.pruned(progress.highlights)
        progress.updatedAt = h.updatedAt
        // something you highlight is something you are working on
        if progress.status(r.itemId) == .new {
            let item = progress.items[r.itemId] ?? LearnItem(id: r.itemId, title: r.itemTitle, source: r.source,
                sourceKind: r.format == .video ? "youtube" : (r.format == .podcast ? "podcast" : (r.format == .wiki ? "wikipedia" : "feed")),
                format: r.format, url: r.url, topicId: topic, addedAt: today)
            progress.setStatus(item, .inProgress, day: today)
        }
        pushProgressSoon()
        return nil
    }

    /// Creates a Schicht Habits card right away (queued while offline)
    func createCard(_ card: Card) {
        cards.append(card)
        DiskStore.save(cards, "cards")
        pendingCards.append(card)
        DiskStore.save(pendingCards, "pendingcards")
        Task {
            do { try await flushPending() } catch { syncState = .error("Offline – die Karte wird später übertragen.") }
        }
    }

    func updateHighlightNote(_ h: Highlight, _ note: String) {
        let n = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard n.count >= Highlights.minNote, var x = progress.highlights[h.id] else { return }
        x.note = String(n.prefix(Highlights.maxNote))
        x.updatedAt = Date().timeIntervalSince1970 * 1000
        progress.highlights[h.id] = x
        progress.updatedAt = x.updatedAt
        pushProgressSoon()
    }

    func deleteHighlight(_ h: Highlight) {
        guard var x = progress.highlights[h.id] else { return }
        x.deleted = true
        x.quote = ""; x.note = ""
        x.updatedAt = Date().timeIntervalSince1970 * 1000
        progress.highlights[h.id] = x
        progress.updatedAt = x.updatedAt
        pushProgressSoon()
    }

    // MARK: queue (Inbox / News), signal, filters

    func select(_ f: FeedItem) {
        selectedFeed = f
        selected = learnItem(f)
    }

    func toggle(_ f: QuickFilter) {
        if quickFilters.contains(f) { quickFilters.remove(f) } else {
            quickFilters.insert(f)
            if f == .short { quickFilters.remove(.deep) }
            if f == .deep { quickFilters.remove(.short) }
        }
        UserDefaults.standard.set(quickFilters.map(\.rawValue), forKey: "quickFilters")
    }

    /// Average of your star ratings for a source (by name)
    func sourceStars(_ sourceName: String) -> Double? { Ratings.average(progress.ratings, source: sourceName)?.average }

    func rate(_ item: LearnItem, stars: Int) {
        progress.ratings[item.id] = SourceRating(source: item.source, stars: stars, day: today)
        progress.updatedAt = Date().timeIntervalSince1970 * 1000
        queueCache = nil
        pushProgressSoon()
    }

    /// On-device check of your summary: keyword coverage, plus sentence similarity for points it misses
    func feynmanCheck(summary: String, points: [KeyPoint]) -> Feynman.Result {
        var r = Feynman.check(summary: summary, points: points)
        let sentences = Feynman.sentences(summary)
        guard !sentences.isEmpty else { return r }
        var stillMissed: [KeyPoint] = []
        for p in r.missed {
            let near = SemanticIndex.shared.nearest(to: p.text, queryKey: "kp:\(p.id)", candidates: sentences.enumerated().map { ("s\($0.offset):\($0.element)", $0.element) },
                                                    limit: 1, maxDistance: 0.4)
            if near.isEmpty { stillMissed.append(p) } else { r.covered.append(p) }
        }
        r.missed = stillMissed
        return r
    }

    func signal(_ f: FeedItem) -> Double? {
        Signal.score(sourceStars: sourceStars(f.sourceName), aiValue: aiActive ? labels[f.id].map { $0.value - ($0.offLevel ? 1 : 0) } : nil)
    }

    func passesQuickFilters(_ f: FeedItem) -> Bool {
        let m = minutes(f)?.minutes
        if quickFilters.contains(.short), !(m.map { $0 < 5 } ?? false) { return false }
        if quickFilters.contains(.deep), !(m.map { $0 >= 15 } ?? false) { return false }
        if quickFilters.contains(.highSignal), !(signal(f).map { $0 >= 4 } ?? false) { return false }
        return true
    }

    private var newsSourceIDs: Set<String> { Set(sourceEntries.filter { $0.topicId == "news" && $0.enabled }.map(\.id)) }

    func isNews(_ f: FeedItem) -> Bool {
        newsSourceIDs.contains(f.sourceID ?? "") || (aiActive && labels[f.id]?.topic == "news")
    }

    @ObservationIgnored private var queueCache: (key: String, inbox: [FeedItem], news: [FeedItem])?

    /// Lists change only when feeds, labels, states or sources change
    private var queueKey: String {
        "\(feedItems.count)-\(feedItems.values.reduce(0) { $0 + $1.count })-\(labels.count)-\(progress.updatedAt)-\(aiActive)-\(Int(Date().timeIntervalSince1970 / 3600))"
    }

    private func queues() -> (inbox: [FeedItem], news: [FeedItem]) {
        let key = queueKey
        if let c = queueCache, c.key == key { return (c.inbox, c.news) }
        let r = (computeInbox(), computeNews())
        queueCache = (key, r.0, r.1)
        return r
    }

    func newsItems() -> [FeedItem] { queues().news }
    func inboxItems() -> [FeedItem] { queues().inbox }

    /// News: from news sources (or sorted there), not older than 3 days, not triaged yet
    private func computeNews() -> [FeedItem] {
        let ids = newsSourceIDs
        let ai = aiActive
        var seen = Set<String>()
        return feedItems.values.joined()
            .filter { (ids.contains($0.sourceID ?? "") || (ai && labels[$0.id]?.topic == "news")) && seen.insert($0.id).inserted }
            .filter { Expiry.daysLeft(published: $0.published) != nil && progress.status($0.id) == .new && !YouTube.isShort($0) }
            .sorted { ($0.published ?? .distantPast) > ($1.published ?? .distantPast) }
    }

    /// Pure noise for the News page: learning value 0 (sport results, weather, crime briefs …)
    func isNoise(_ f: FeedItem) -> Bool { labels[f.id].map { $0.value == 0 } ?? false }

    func ressort(_ f: FeedItem) -> Ressort {
        let lang = sourceLanguage[f.sourceID ?? ""] ?? "de"
        return Ressort.of(source: f.sourceName, language: lang, topic: aiActive ? labels[f.id]?.topic : nil)
    }

    private var sourceLanguage: [String: String] {
        Dictionary(sourceEntries.map { ($0.id, $0.source.language) }, uniquingKeysWith: { a, _ in a })
    }

    func topStories(_ items: [FeedItem]) -> [StoryClusters.Cluster] {
        StoryClusters.build(items, labels: aiActive ? labels : [:], limit: 6)
    }

    /// Sidebar badge: new top stories you have not opened yet (instead of a count of expiring items)
    var newTopStories: Int {
        let key = queueKey
        if let c = topStoriesCache, c.key == key { return c.count }
        let n = topStories(newsItems().filter { !isNoise($0) }).filter { progress.status($0.main.id) == .new }.count
        topStoriesCache = (key, n)
        return n
    }
    @ObservationIgnored private var topStoriesCache: (key: String, count: Int)?
    /// Trust score: item id → number of outlets reporting the same story (news only)
    @ObservationIgnored var coverageCache: (key: String, map: [String: Int])?
    var trustKey: String { queueKey }

    var expiringNewsCount: Int { newsItems().filter { (Expiry.daysLeft(published: $0.published) ?? 9) <= 1 }.count }

    /// Inbox: new, not yet triaged items from your other sources (last 3 weeks)
    private func computeInbox() -> [FeedItem] {
        let ids = newsSourceIDs
        let ai = aiActive
        let enabled = Set(sourceEntries.filter(\.enabled).map(\.id))
        let cutoff = Date().addingTimeInterval(-21 * 86400)
        var seen = Set<String>()
        return feedItems.values.joined()
            .filter { enabled.contains($0.sourceID ?? "") && !ids.contains($0.sourceID ?? "") && seen.insert($0.id).inserted }
            .filter { !(ai && labels[$0.id]?.topic == "news") && progress.status($0.id) == .new && !YouTube.isShort($0) }
            .filter { ($0.published ?? Date()) > cutoff }
            .sorted { ($0.published ?? .distantPast) > ($1.published ?? .distantPast) }
    }

    /// Sorted by signal (unknown = 2.5), newest first within the same signal
    func bySignal(_ items: [FeedItem]) -> [FeedItem] {
        items.sorted { a, b in
            let sa = signal(a) ?? 2.5, sb = signal(b) ?? 2.5
            if abs(sa - sb) > 0.01 { return sa > sb }
            return (a.published ?? .distantPast) > (b.published ?? .distantPast)
        }
    }

    /// The running 10-minute session (full window)
    var session: [TenMinutes.Step]?

    /// "Ich habe 10 Minuten": 3 due cards, 1 reflection on an older highlight, 1 short read or a 90-second clip
    func startTenMinutes() {
        let reads = inboxItems().filter { !$0.isPaid && !$0.isPodcast }.prefix(300).map { f in
            TenMinutes.ReadCandidate(id: f.id, minutes: minutes(f)?.minutes, isVideo: f.isVideo, signal: signal(f) ?? 2.5,
                                     chapterStart: f.chapters.flatMap { $0.count > 1 ? Double($0[1].seconds) : nil })
        }
        session = TenMinutes.plan(dueCards: queue().ids, highlights: Array(progress.highlights.values), reads: Array(reads), today: today)
    }

    func endSession() { session = nil }

    /// Audio-Briefing: reads your recent highlights and notes (⌘⇧A toggles)
    func startBriefing() {
        if briefing.isSpeaking { briefing.stop(); return }
        page = .briefing
        briefing.start(Briefing.parts(Array(progress.highlights.values), today: today))
    }

    /// Saves a link from the palette: on your list right away, title fetched in the background
    func saveURL(_ url: URL) {
        let id = url.absoluteString
        let item = LearnItem(id: id, title: url.host ?? id, source: HiddenElements.site(url.host), sourceKind: "feed", format: .article,
                             url: id, topicId: nil, addedAt: today)
        setStatus(item, .queued)
        Task {
            var req = URLRequest(url: url)
            req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
            guard let (data, _) = try? await URLSession.shared.data(for: req),
                  let title = SourceCatalog.feedTitle(data), var it = progress.items[id] else { return }
            it.title = title
            it.updatedAt = Date().timeIntervalSince1970 * 1000
            progress.items[id] = it
            pushProgressSoon()
        }
    }

    // MARK: reader / video workspace

    func openReader(_ item: LearnItem, feed: FeedItem? = nil) {
        if page != .reader && page != .video { previousPage = page }
        open = OpenTarget(item: item, feed: feed)
        selected = item
        if let feed { selectedFeed = feed }
        started(item)
        page = .reader
    }

    func openVideo(_ item: LearnItem, feed: FeedItem? = nil, start: Double? = nil) {
        if page != .reader && page != .video { previousPage = page }
        open = OpenTarget(item: item, feed: feed, chapters: feed?.chapters ?? [], start: start)
        selected = item
        if let feed { selectedFeed = feed }
        started(item)
        page = .video
    }

    /// Settings live in the main window (no separate window); optionally on a tab and filtered by topic
    func openSettings(tab: String? = nil, topic: String? = nil) {
        if let tab { UserDefaults.standard.set(tab, forKey: "settingsTab") }
        if let topic { UserDefaults.standard.set(topic, forKey: "sourcesTopicFilter") }
        page = .settings
    }

    func closeOpen() {
        if page == .contrast { page = pageBeforeContrast; contrastQuery = nil; return }
        page = previousPage
        open = nil
    }

    /// The item the Kontrast page is about
    var contrastItem: LearnItem?
    private var pageBeforeContrast: Page = .today

    /// Kontrast page in the centre column for the selected / open item
    func openContrast() {
        guard let it = selected ?? open?.item else { return }
        contrastItem = it
        if page != .contrast { pageBeforeContrast = page }
        page = .contrast
    }

    func addTerm(_ term: String, definition: String, draft: GlossaryDraft) {
        let t = term.trimmingCharacters(in: .whitespacesAndNewlines)
        let d = definition.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, d.count >= 3 else { return }
        var entry = Glossary.existing(t, in: progress.glossary)
            ?? GlossaryTerm(term: t, definition: d, sourceTitle: draft.sourceTitle, sourceURL: draft.sourceURL, context: draft.context, created: today)
        entry.term = t
        entry.definition = d
        if entry.context.isEmpty { entry.context = draft.context }
        entry.updatedAt = Date().timeIntervalSince1970 * 1000
        progress.glossary[entry.id] = entry
        progress.glossary = Glossary.merged(progress.glossary, [:])
        progress.updatedAt = entry.updatedAt
        pushProgressSoon()
    }

    func deleteTerm(_ t: GlossaryTerm) {
        guard var x = progress.glossary[t.id] else { return }
        x.deleted = true; x.definition = ""; x.context = ""
        x.updatedAt = Date().timeIntervalSince1970 * 1000
        progress.glossary[t.id] = x
        progress.updatedAt = x.updatedAt
        pushProgressSoon()
    }

    // MARK: inspector context

    struct ArchiveLink: Identifiable {
        var id: String
        var title: String
        var quote: String?
        var when: String
        var highlight: Highlight?
        var item: LearnItem?
        /// A matching stretch of an older video / podcast: open it at this second
        var start: Double? = nil
    }

    /// Saved items and highlights that are close in meaning (on-device sentence vectors)
    func archiveLinks(for item: LearnItem) -> [ArchiveLink] {
        let query = [item.title, selectedFeed?.id == item.id ? selectedFeed?.summary : nil, TextCache.load(item.id).map { String($0.prefix(400)) }]
            .compactMap { $0 }.joined(separator: ". ")
        var candidates: [(String, String)] = []
        var byKey: [String: ArchiveLink] = [:]
        let now = Date().timeIntervalSince1970 * 1000
        func ago(_ ms: Double) -> String {
            let days = Int((now - ms) / 86_400_000)
            switch days {
            case ..<1: return "heute"
            case 1: return "gestern"
            case 2..<14: return "vor \(days) Tagen"
            case 14..<60: return "vor \(days / 7) Wochen"
            default: return "vor \(days / 30) Monaten"
            }
        }
        for h in Highlights.visible(progress.highlights) where h.itemId != item.id {
            let k = "h:\(h.id)"
            candidates.append((k, [h.quote, h.note].joined(separator: " ")))
            byKey[k] = ArchiveLink(id: k, title: h.itemTitle, quote: h.quote.isEmpty ? h.note : h.quote, when: "Highlight · \(ago(h.updatedAt))", highlight: h)
        }
        for it in progress.items.values where it.id != item.id && [.queued, .inProgress, .done, .archived].contains(it.status) {
            let k = "i:\(it.id)"
            candidates.append((k, it.title))
            byKey[k] = ArchiveLink(id: k, title: it.title, quote: nil, when: "\(ago(it.updatedAt).prefix(1).uppercased() + ago(it.updatedAt).dropFirst()) gespeichert", item: it)
        }
        // matching paragraphs of older texts and stretches of older videos (cached on this Mac, ⌘K's passages)
        ArchiveSearch.shared.build(self)
        for p in ArchiveSearch.shared.recentPassages(excluding: item.id, limit: 250) {
            let k = "p:\(p.id)"
            let it = progress.items[p.itemId] ?? LearnItem(id: p.itemId, title: p.title, source: p.source, sourceKind: "feed", format: p.format, url: p.url, addedAt: today)
            candidates.append((k, p.text))
            byKey[k] = ArchiveLink(id: k, title: p.title, quote: String(p.text.prefix(220)),
                                   when: p.kind == .transcript ? "Stelle bei \(p.section)" : "Absatz aus \(p.source)", item: it, start: p.timestamp)
        }
        guard !candidates.isEmpty else { return [] }
        let qk = Contrast.keywords(query)
        let text = Dictionary(candidates, uniquingKeysWith: { a, _ in a })
        // a link needs a shared keyword or a very close meaning (short titles embed coarsely)
        return SemanticIndex.shared.nearest(to: query, queryKey: "q:\(item.id)", candidates: candidates, limit: 5)
            .filter { $0.1 < 0.33 || qk.intersection(Contrast.keywords(text[$0.0] ?? "")).count >= 2 }
            .compactMap { byKey[$0.0] }
    }

    func glossaryTerms(for item: LearnItem) -> [GlossaryTerm] {
        let text = [item.title, selectedFeed?.id == item.id ? selectedFeed?.summary : nil, TextCache.load(item.id)].compactMap { $0 }.joined(separator: " ")
        return Glossary.terms(in: text, from: progress.glossary)
    }

    /// Other outlets on the same subject (links only)
    func contrast(for item: LearnItem) -> [FeedItem] {
        let pool = Array(feedItems.values.joined())
        guard let feed = (selectedFeed?.id == item.id ? selectedFeed : nil) ?? pool.first(where: { $0.id == item.id }) else {
            let fake = FeedItem(title: item.title, link: item.url, summary: "", published: nil, imageURL: nil, sourceName: item.source, isVideo: false)
            return Contrast.others(for: fake, in: pool, labels: aiActive ? labels : [:])
        }
        return Contrast.others(for: feed, in: pool, labels: aiActive ? labels : [:])
    }

    // MARK: Direction A (Heute · News · Bibliothek)

    /// Which top tab a page belongs to
    var section: Page {
        switch page {
        case .today: return .today
        case .news: return .news
        case .markets: return .markets
        case .reader, .video, .contrast: return previousSection
        default: return .library
        }
    }
    @ObservationIgnored private var previousSection: Page = .today

    /// Opens anything in the right place (reader, video workspace, podcast player)
    func openItem(_ item: LearnItem, feed: FeedItem? = nil) {
        previousSection = section
        let f = feed ?? feedItems.values.joined().first { $0.id == item.id }
        if let f, f.isPodcast { player.play(f); started(item); return }
        if item.format == .video || f?.isVideo == true { openVideo(item, feed: f) } else { openReader(item, feed: f) }
    }

    /// HEUTE LESEN: the Wikipedia discovery of the day, else the best unseen article of "Dein Tag"
    func todayMain(topic: Topic) -> LearnItem? {
        if let a = discoveries[topic.id] { return learnItem(a, topic: topic) }
        return dailyPicks(count: 6).first { !$0.isVideo && !$0.isPodcast }.map { learnItem($0) }
    }

    /// FALLS NOCH ZEIT IST: exactly two items, preferably one video and one article
    func todayExtras(excluding ids: [String]) -> [FeedItem] {
        let picks = dailyPicks(count: 8).filter { !ids.contains($0.id) && !$0.isPodcast }
        var out: [FeedItem] = []
        if let v = picks.first(where: \.isVideo) { out.append(v) }
        for p in picks where out.count < 2 && !out.contains(where: { $0.id == p.id }) { out.append(p) }
        return out
    }

    /// News items are "gelesen", learning content (Wikipedia, videos, podcasts, long reads) "gelernt"
    func isNewsItem(_ item: LearnItem) -> Bool {
        if item.format != .article { return false }
        let names = Set(sourceEntries.filter { $0.topicId == "news" || ($0.topicId == Markets.topicId && $0.source.kind == .feed) }.map(\.source.name))
        if names.contains(item.source) { return true }
        if let f = feedItems.values.joined().first(where: { $0.id == item.id }) { return isNews(f) }
        return false
    }

    func doneLabel(_ item: LearnItem) -> String { isNewsItem(item) ? "Gelesen" : "Gelernt" }

    func metaLine(_ f: FeedItem) -> String {
        let source = f.sourceName.components(separatedBy: " – ").first ?? f.sourceName
        let kind = f.isPodcast ? "Podcast" : (f.isVideo ? "Video" : "Artikel")
        let m = minutes(f).map { "\($0.estimated ? "≈ " : "")\($0.minutes) Min" }
        return [source, kind, m].compactMap { $0 }.joined(separator: " · ")
    }

    func metaLine(_ item: LearnItem) -> String {
        if let f = feedItems.values.joined().first(where: { $0.id == item.id }) { return metaLine(f) }
        let source = item.format == .wiki ? "Wikipedia" : (item.source.components(separatedBy: " – ").first ?? item.source)
        let words = TextCache.load(item.id).map { ReadingTime.words($0) } ?? 0
        // for Wikipedia only the extract is known until the article was opened once – no misleading "1 Min"
        let m = words > 0 ? ReadingTime.minutes(words: words) : (item.format == .wiki ? nil : item.durationMinutes)
        return [source, m.map { "\($0) Min" }].compactMap { $0 }.joined(separator: " · ")
    }

    /// Original extract / teaser (never generated)
    func extract(for item: LearnItem) -> String {
        if item.format == .wiki, let a = discoveries.values.first(where: { "wiki:\($0.enTitle)" == item.id }) { return a.extract }
        return feedItems.values.joined().first { $0.id == item.id }?.summary ?? ""
    }

    func stars(for item: LearnItem) -> Double? {
        if let f = feedItems.values.joined().first(where: { $0.id == item.id }) { return signal(f) }
        return sourceStars(item.source)
    }

    /// "aktuell bis Dienstag" (news expire after 3 days)
    func validUntil(_ f: FeedItem) -> String? {
        guard let d = f.published else { return nil }
        let until = d.addingTimeInterval(Double(Expiry.newsDays) * 86400)
        guard until > Date() else { return nil }
        return Calendar.current.isDateInTomorrow(until) ? "morgen" : until.formatted(.dateTime.weekday(.wide).locale(.de))
    }

    struct NewsBrief { var stories: [StoryClusters.Cluster]; var background: [FeedItem]; var updated: Date; var minutes: Int }

    /// DAS WICHTIGSTE HEUTE (≤ 3 stories by outlets × value × freshness, duplicates merged) and HINTERGRUND (2 explainers)
    func newsBrief(filter: (FeedItem) -> Bool = { _ in true }) -> NewsBrief {
        let items = newsItems().filter { !isNoise($0) && filter($0) }
        var clusters = StoryClusters.build(items, labels: aiActive ? labels : [:], minOutlets: 1, limit: 40)
        func importance(_ c: StoryClusters.Cluster) -> Double {
            let age = Date().timeIntervalSince(c.freshest ?? .distantPast) / 3600
            return Double(c.outlets.count) * 2 + (signal(c.main) ?? 2.5) - min(3, age / 12)
        }
        clusters.sort { importance($0) > importance($1) }
        let stories = Array(clusters.prefix(3))
        let words = stories.reduce(into: Set<String>()) { $0.formUnion(Contrast.keywords($1.main.title + " " + $1.main.summary)) }
        let newsIDs = Set(sourceEntries.filter { $0.topicId == "news" }.map(\.id))
        let explainers = feedItems.values.joined().filter { f in
            !newsIDs.contains(f.sourceID ?? "") && progress.status(f.id) == .new && !YouTube.isShort(f)
                && (f.isPodcast || (minutes(f)?.minutes ?? 0) >= 10 || ["Our World in Data", "Aeon", "The Conversation", "Deutschlandfunk"].contains { f.sourceName.hasPrefix($0) })
        }
        let ranked = explainers.map { f in (f, Double(words.intersection(Contrast.keywords(f.title + " " + f.summary)).count) * 2 + (signal(f) ?? 2.5)) }
            .sorted { $0.1 > $1.1 }
        var bg: [FeedItem] = []
        for (f, _) in ranked where bg.count < 2 && !bg.contains(where: { ContrastRanking.outlet($0.sourceName) == ContrastRanking.outlet(f.sourceName) }) { bg.append(f) }
        let updated = fetchStatus.values.compactMap(\.lastLoaded).max() ?? Date()
        let mins = max(1, stories.reduce(0) { $0 + (minutes($1.main)?.minutes ?? 3) } / 2)
        return NewsBrief(stories: stories, background: bg, updated: updated, minutes: mins)
    }

    /// Amber dot on "News": one of today's top stories is new since you last looked
    var hasUnreadNews: Bool {
        let seen = Set(UserDefaults.standard.stringArray(forKey: "newsSeen") ?? [])
        return newsBrief().stories.contains { !seen.contains($0.main.id) && progress.status($0.main.id) == .new }
    }

    func markNewsSeen() {
        UserDefaults.standard.set(newsBrief().stories.map(\.main.id), forKey: "newsSeen")
    }

    // MARK: Wiederentdecken

    var resurfacing: [Resurfacing.Entry] { Resurfacing.due(progress, today: today) }

    /// "Behalten": comes back after the next interval (3 → 10 → 30 days, then done)
    func keep(_ e: Resurfacing.Entry) {
        progress.resurface[e.key] = Resurfacing.kept(e.state, today: today)
        progress.updatedAt = Date().timeIntervalSince1970 * 1000
        pushProgressSoon()
    }

    /// "Archivieren": never again (items also move to the archive)
    func archive(_ e: Resurfacing.Entry) {
        progress.resurface[e.key] = Resurface(stage: Resurfacing.finished, due: today)
        if case .item(let it) = e.kind { progress.setStatus(it, .archived, day: today) }
        progress.updatedAt = Date().timeIntervalSince1970 * 1000
        pushProgressSoon()
    }

    var learnedToday: Int { progress.perDay[today] ?? 0 }
    var capReached: Bool { DailyCap.reached(learnedToday: learnedToday, cap: settings.dailyCap) }

    /// Items of "Meine Liste" with one of the given states, newest change first
    func listItems(_ states: Set<ItemStatus>) -> [LearnItem] {
        progress.items.values.filter { states.contains($0.status) }.sorted { $0.updatedAt > $1.updatedAt }
    }

    /// Sources that are switched on for a topic
    func sources(for topic: Topic) -> [ContentSource] {
        allSources(for: topic).filter { isEnabled($0) }
    }

    /// All sources of a topic (after topic overrides), switched on or off
    func allSources(for topic: Topic) -> [ContentSource] {
        SourceCatalog.sources(for: topic.id, progress, includeOff: true)
    }

    func isEnabled(_ s: ContentSource) -> Bool { SourceCatalog.isEnabled(s, progress) }

    var sourceEntries: [SourceEntry] { SourceCatalog.entries(progress) }

    /// Switch any source on or off (built-in: hidden/enabled sets; own: same)
    func setEnabled(_ s: ContentSource, _ on: Bool) {
        if s.optional {
            if on { progress.enabledSources.insert(s.id) } else { progress.enabledSources.remove(s.id) }
        } else {
            if on { progress.hiddenSources.remove(s.id) } else { progress.hiddenSources.insert(s.id) }
        }
        progress.updatedAt = Date().timeIntervalSince1970 * 1000
        pushProgressSoon()
        if on { Task { await loadSources([s]) } }
    }

    func setTopic(_ topicId: String, for entry: SourceEntry) {
        SourceCatalog.setTopic(topicId, for: entry, in: &progress)
        pushProgressSoon()
    }

    /// Removes an own source completely
    func removeSource(_ s: ContentSource) {
        for k in progress.addedSources.keys { progress.addedSources[k]?.removeAll { $0.id == s.id } }
        progress.topicOverrides[s.id] = nil
        progress.updatedAt = Date().timeIntervalSince1970 * 1000
        pushProgressSoon()
    }

    func restoreDefaultSources() {
        SourceCatalog.restoreDefaults(&progress)
        pushProgressSoon()
    }

    @discardableResult
    func importSources(_ list: [SourceCatalog.Imported]) -> Int {
        let n = SourceCatalog.importSources(list, into: &progress)
        if n > 0 { pushProgressSoon(); Task { await loadAllFeeds(force: true) } }
        return n
    }

    func exportOPML() -> String { SourceCatalog.opml(sourceEntries, channelIDs: channelIDs) }

    /// Last fetch per source: when, how many items, or the error
    var fetchStatus: [String: FetchStatus] = [:]

    func loadSources(_ list: [ContentSource]) async {
        await withTaskGroup(of: (String, [FeedItem]?).self) { group in
            for s in list { group.addTask { [channelIDs] in (s.id, await Self.fetch(s, knownChannel: channelIDs[s.value])) } }
            for await (id, items) in group { store(id, items) }
        }
        DiskStore.save(feedItems, "feeds")
    }

    /// Switch an optional source (e.g. a subscription) on or off
    func setEnabled(_ s: ContentSource, _ on: Bool, in topic: Topic) { setEnabled(s, on) }

    /// Topic of each source id (built-in and own, after overrides)
    var topicOfSource: [String: String] {
        Dictionary(sourceEntries.map { ($0.id, $0.topicId) }, uniquingKeysWith: { a, _ in a })
    }

    func shouldOpenInApp(paid: Bool) -> Bool {
        switch settings.openInApp {
        case .always: return true
        case .never: return false
        case .paidOnly: return paid
        }
    }

    func addSource(_ s: ContentSource, to topic: Topic) {
        progress.addedSources[topic.id, default: []].append(s)
        progress.updatedAt = Date().timeIntervalSince1970 * 1000
        pushProgressSoon()
        Task { await loadFeeds(for: topic) }
    }

    func hideSource(_ s: ContentSource, in topic: Topic) {
        if let i = progress.addedSources[topic.id]?.firstIndex(of: s) {
            progress.addedSources[topic.id]?.remove(at: i)
        } else {
            progress.hiddenSources.insert(s.id)
        }
        progress.updatedAt = Date().timeIntervalSince1970 * 1000
        pushProgressSoon()
    }

    func loadFeatured() async {
        let lang = settings.preferGerman ? "de" : "en"
        if let f = try? await Wikipedia.featured(day: DayKey.key(Date()), lang: lang) { featured = f }
    }

    /// A random important article of the topic that the user has not seen yet
    func discover(_ topic: Topic) async {
        guard !loadingDiscovery.contains(topic.id) else { return }
        loadingDiscovery.insert(topic.id)
        discoveryError[topic.id] = nil
        defer { loadingDiscovery.remove(topic.id) }
        do {
            var pool: [String] = []
            let levels = settings.depth >= 5 ? [5, 4] : [4]
            for level in levels {
                for section in topic.vitalPages {
                    let key = "\(level)/\(section)"
                    // A real section has hundreds of articles; an empty or tiny list means a failed fetch.
                    if (vitalCache[key]?.count ?? 0) < 20 {
                        let titles = try await Wikipedia.vitalArticles(level: level, section: section)
                        if titles.isEmpty {
                            vitalCache[key] = nil
                        } else {
                            vitalCache[key] = titles
                            DiskStore.save(vitalCache, "vital")
                        }
                    }
                    pool += vitalCache[key] ?? []
                }
            }
            let fresh = pool.filter { progress.seen["wiki:\($0)"] == nil }
            for _ in 0..<5 {
                guard let pick = (fresh.isEmpty ? pool : fresh).randomElement() else { break }
                var summary: ArticleSummary?
                if settings.preferGerman, let de = await Wikipedia.germanTitle(of: pick) {
                    summary = try? await Wikipedia.summary(title: de, lang: "de", enTitle: pick)
                }
                if summary == nil { summary = try? await Wikipedia.summary(title: pick, lang: "en", enTitle: pick) }
                if let summary, summary.extract.count > 120 {
                    discoveries[topic.id] = summary
                    progress.markSeen("wiki:\(pick)", day: today)
                    pushProgressSoon()
                    return
                }
                progress.markSeen("wiki:\(pick)", day: today)
            }
            discoveryError[topic.id] = "Kein Artikel gefunden."
        } catch {
            discoveryError[topic.id] = "Wikipedia ist gerade nicht erreichbar."
        }
    }

    func loadFeeds(for topic: Topic) async {
        await withTaskGroup(of: (String, [FeedItem]?).self) { group in
            for s in sources(for: topic) {
                group.addTask { [channelIDs] in (s.id, await Self.fetch(s, knownChannel: channelIDs[s.value])) }
            }
            for await (id, items) in group { store(id, items) }
        }
        // remember resolved YouTube channel ids
        for s in sources(for: topic) where s.kind == .youtube && channelIDs[s.value] == nil {
            if let id = await Self.resolveChannel(s.value) { channelIDs[s.value] = id }
        }
        DiskStore.save(channelIDs, "channels")
        DiskStore.save(feedItems, "feeds")
    }

    /// Loads every enabled source of every topic (at most every 30 minutes), then lets the curator sort new items
    func loadAllFeeds(force: Bool = false) async {
        if !force, let last = lastFullLoad, Date().timeIntervalSince(last) < 1800 { return }
        lastFullLoad = Date()
        let all = Topics.all.flatMap { sources(for: $0) }
        var unique: [String: ContentSource] = [:]
        for s in all { unique[s.id] = s }
        await withTaskGroup(of: (String, [FeedItem]?).self) { group in
            var running = 0
            for s in unique.values {
                if running >= 8 { if let (id, items) = await group.next() { store(id, items) }; running -= 1 }
                group.addTask { [channelIDs] in (s.id, await Self.fetch(s, knownChannel: channelIDs[s.value])) }
                running += 1
            }
            for await (id, items) in group { store(id, items) }
        }
        DiskStore.save(feedItems, "feeds")
        curateInBackground()
    }

    private func store(_ id: String, _ items: [FeedItem]?) {
        if let items, !items.isEmpty {
            feedItems[id] = items
            fetchStatus[id] = FetchStatus(lastLoaded: Date(), count: items.count, error: nil)
        } else {
            fetchStatus[id] = FetchStatus(lastLoaded: fetchStatus[id]?.lastLoaded, count: feedItems[id]?.count ?? 0,
                                          error: items == nil ? "Laden fehlgeschlagen" : "Keine Einträge")
        }
        DiskStore.save(fetchStatus, "fetchstatus")
    }

    /// Items of a topic: from its own sources, plus items from other sources (e.g. BBC front page) that the
    /// curator put on this topic.
    func items(for topic: Topic, kind: ItemKind, paid: PaidFilter = .all, budget: TimeBudget = .any) -> [FeedItem] {
        let own = sources(for: topic).filter { kindOf($0) == kind }
        var list = own.flatMap { feedItems[$0.id] ?? [] }
        if settings.useAI && !labels.isEmpty {
            let ownIDs = Set(own.map(\.id))
            let others = Topics.all.flatMap { sources(for: $0) }.filter { kindOf($0) == kind && !ownIDs.contains($0.id) }
            var added = Set<String>()
            for s in others where added.insert(s.id).inserted {
                // only things worth a look move across topics; noise stays on its own source's page
                list += (feedItems[s.id] ?? []).filter { labels[$0.id].map { $0.topic == topic.id && $0.value >= 1 } ?? false }
            }
        }
        list = list.filter { !YouTube.isShort($0) && !progress.status($0.id).isHidden && fits($0, budget) }
        switch paid {
        case .all: break
        case .free: list = list.filter { !$0.isPaid }
        case .paid: list = list.filter(\.isPaid)
        }
        return list.sorted { ($0.published ?? .distantPast) > ($1.published ?? .distantPast) }
    }

    /// Legacy helper (videos or articles)
    func items(for topic: Topic, videos: Bool) -> [FeedItem] { items(for: topic, kind: videos ? .videos : .articles) }

    /// Topic an item belongs to (curator label first, else its source's topic)
    func topicOf(_ item: FeedItem) -> Topic? {
        if aiActive, let l = labels[item.id], let t = Topics.byID(l.topic) { return t }
        return topicOfSource[item.sourceID ?? ""].flatMap(Topics.byID)
    }

    func kindOf(_ s: ContentSource) -> ItemKind {
        switch s.kind {
        case .youtube: return .videos
        case .podcast: return .podcasts
        case .feed: return .articles
        }
    }

    /// Sorted (and optionally only worthwhile) groups for a list
    func groups(_ items: [FeedItem]) -> [ItemGroup] {
        let useLabels = settings.useAI ? labels : [:]
        return Curation.groups(Curation.sorted(items, labels: useLabels, onlyWorthwhile: settings.onlyWorthwhile && aiActive), labels: useLabels)
    }

    /// Apple Intelligence can be used and is switched on
    var aiActive: Bool { settings.useAI && Curator.isAvailable }

    // MARK: curator

    /// Labels new items in the background, 20 per request, newest first; results are cached on disk.
    func curateInBackground() {
        guard aiActive, !curating else { return }
        let all = feedItems.values.flatMap { $0 }.sorted { ($0.published ?? .distantPast) > ($1.published ?? .distantPast) }
        let todo = Array(Curation.pending(all, labels: labels).prefix(400))
        guard !todo.isEmpty else { return }
        curating = true
        let sourceTopic = topicOfSource
        Task {
            for batch in Curation.batches(todo) {
                guard settings.useAI else { break }
                let result = await Curator.label(batch, fallbackTopic: { sourceTopic[$0.sourceID ?? ""] ?? "news" })
                labels.merge(result) { _, new in new }
                DiskStore.save(labels, "curation")
            }
            curating = false
        }
    }

    /// "Dein Tag": about five unseen items across different topics, avoiding topics already covered today
    func dailyPicks(count: Int = 5, budget: TimeBudget = .any) -> [FeedItem] {
        let sourceTopic = topicOfSource
        let useLabels = aiActive ? labels : [:]
        var candidates: [Curation.Candidate] = []
        var topicOfItem: [String: String] = [:]
        for t in Topics.all {
            for s in sources(for: t) {
                // business news lives on "Börse & Wirtschaft", not in "Dein Tag"
                if t.id == Markets.topicId && s.kind == .feed { continue }
                for item in feedItems[s.id] ?? [] where !YouTube.isShort(item) && fits(item, budget) {
                    let l = useLabels[item.id]
                    let topic = l?.topic ?? sourceTopic[s.id] ?? t.id
                    topicOfItem[item.id] = topic
                    // without labels: free articles/videos from the last week count as average
                    var value = l.map { $0.value - ($0.offLevel ? 1 : 0) } ?? (item.isPaid ? 0 : 1)
                    if l == nil, let d = item.published, Date().timeIntervalSince(d) > 7 * 86400 { value = 0 }
                    candidates.append(.init(item: item, topic: topic, value: value))
                }
            }
        }
        let covered = Set(progress.done.filter { $0.value == today }.keys.compactMap { topicOfItem[$0] })
        return Curation.dailyPicks(candidates, coveredToday: covered, isSeen: { self.progress.status($0) != .new }, count: count)
    }

    nonisolated static func resolveChannel(_ handle: String) async -> String? {
        guard let url = URL(string: "https://www.youtube.com/@\(handle)") else { return nil }
        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
        req.setValue("CONSENT=YES+1", forHTTPHeaderField: "Cookie")
        guard let (data, _) = try? await URLSession.shared.data(for: req), let html = String(data: data, encoding: .utf8) else { return nil }
        return YouTube.channelID(fromPage: html)
    }

    nonisolated static func fetch(_ s: ContentSource, knownChannel: String?) async -> [FeedItem]? {
        let url: URL
        switch s.kind {
        case .feed:
            guard let u = URL(string: s.value) else { return nil }
            url = u
        case .podcast:
            guard let u = URL(string: s.value) else { return nil }
            url = u
        case .youtube:
            var id = knownChannel ?? (s.value.hasPrefix("UC") && s.value.count == 24 ? s.value : nil)
            if id == nil { id = await resolveChannel(s.value) }
            guard let id else { return nil }
            url = YouTube.feedURL(channelID: id)
        }
        var req = URLRequest(url: url)
        req.setValue("SmartAF/1.0 (macOS feed reader)", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return FeedParser.parse(data, sourceName: s.name, isVideo: s.kind == .youtube).map {
            var item = $0
            item.sourceID = s.id
            if s.paid { item.paid = true }
            return item
        }
    }

    func saveSettings() { DiskStore.save(settings, "settings") }

    /// Cards grouped for the topic pages
    func cards(for topic: Topic) -> [Card] { cards.filter { topic.cardCategories.contains($0.categoryKey) } }
}

// MARK: Börse & Wirtschaft

extension AppModel {
    /// A reading of the learning path as an item (opens in the reader, counts as "gelernt")
    func readingItem(_ r: Markets.Reading) -> LearnItem {
        progress.items[r.id] ?? LearnItem(id: r.id, title: r.title, source: r.source, sourceKind: r.isVideo ? "youtube" : (r.isWikipedia ? "wikipedia" : "feed"),
                                          format: r.isVideo ? .video : (r.isWikipedia ? .wiki : .article), url: r.url, durationMinutes: r.minutes,
                                          topicId: Markets.topicId, addedAt: today)
    }

    func isReadingDone(_ id: String) -> Bool { status(id) == .done || isDone(id) }

    /// Newest business news of the "Börse & Wirtschaft" feeds, one per title, unread first
    func marketNews(limit: Int = 18) -> [FeedItem] {
        guard let t = Topics.byID(Markets.topicId) else { return [] }
        let ids = Set(sources(for: t).filter { $0.kind == .feed }.map(\.id))
        var seen = Set<String>()
        let cutoff = Date().addingTimeInterval(-3 * 86400)
        return ids.flatMap { feedItems[$0] ?? [] }
            .filter { ($0.published ?? .distantPast) > cutoff && !progress.status($0.id).isHidden }
            .sorted { ($0.published ?? .distantPast) > ($1.published ?? .distantPast) }
            .filter { seen.insert(Contrast.keywords(Markets.cleanTitle($0.title)).sorted().joined(separator: " ")).inserted }
            .prefix(limit).map { $0 }
    }

    /// Newest videos and podcasts of the topic
    func marketMedia(limit: Int = 4) -> [FeedItem] {
        guard let t = Topics.byID(Markets.topicId) else { return [] }
        return (items(for: t, kind: .videos).prefix(limit) + items(for: t, kind: .podcasts).prefix(2))
            .sorted { ($0.published ?? .distantPast) > ($1.published ?? .distantPast) }
            .prefix(limit).map { $0 }
    }

    /// Opens a term in the reader: the Wiener Börse lexicon where it has the term, else Wikipedia
    func openTerm(_ term: Markets.Term) {
        let url = term.lookupURL
        let wiki = url == term.wikiURL
        let id = "lp:\(url)"
        let item = progress.items[id] ?? LearnItem(id: id, title: wiki ? term.wiki : term.name, source: term.lookupSource,
                                                   sourceKind: wiki ? "wikipedia" : "feed", format: wiki ? .wiki : .article,
                                                   url: url, topicId: Markets.topicId, addedAt: today)
        openItem(item)
    }
}
