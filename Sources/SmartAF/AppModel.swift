import Foundation
import Observation
import SmartAFCore

enum Page: Hashable {
    case today, review, topic(String), allCards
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
}

@MainActor
@Observable
final class AppModel {
    var page: Page = .today
    var cards: [Card] = []
    var progress = LearnProgress()
    var settings = LocalSettings()
    var syncState: SyncState = .offline
    var pending: [PendingGrade] = []
    var featured: FeaturedDay?
    var feedItems: [String: [FeedItem]] = [:]          // source id → items
    var discoveries: [String: ArticleSummary] = [:]    // topic id → current article
    var loadingDiscovery: Set<String> = []
    var discoveryError: [String: String] = [:]

    private var client: FirestoreClient?
    private var vitalCache: [String: [String]] = [:]   // "5/History" → titles
    private var channelIDs: [String: String] = [:]     // handle → UC…
    private var progressDirty = false

    var isConnected: Bool { client != nil }
    var today: String { DayKey.logicalToday(dayStart: settings.dayStart) }

    init() {
        settings = DiskStore.load(LocalSettings.self, "settings") ?? LocalSettings()
        cards = DiskStore.load([Card].self, "cards") ?? []
        progress = DiskStore.load(LearnProgress.self, "progress") ?? LearnProgress()
        pending = DiskStore.load([PendingGrade].self, "pending") ?? []
        vitalCache = (DiskStore.load([String: [String]].self, "vital") ?? [:]).filter { $0.value.count >= 20 }
        channelIDs = DiskStore.load([String: String].self, "channels") ?? [:]
        feedItems = DiskStore.load([String: [FeedItem]].self, "feeds") ?? [:]
        if let token = Keychain.load() { makeClient(token: token, uid: settings.uid) }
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
        } catch {
            syncState = .error(error.localizedDescription)
        }
    }

    private func flushPending() async throws {
        guard let client, !pending.isEmpty else { return }
        while let first = pending.first {
            try await client.commit(first.writes)
            pending.removeFirst()
            DiskStore.save(pending, "pending")
        }
    }

    private func syncProgress() async throws {
        guard let client else { return }
        if let doc = try await client.get("tracker/smartaf"), let json = doc["data"] as? String,
           let remote = try? JSONDecoder().decode(LearnProgress.self, from: Data(json.utf8)) {
            let merged = progress.merged(with: remote)
            if merged != progress { progress = merged; DiskStore.save(progress, "progress") }
            if merged == remote && !progressDirty { return }
        }
        let data = String(data: try JSONEncoder().encode(progress), encoding: .utf8) ?? "{}"
        try await client.commit([.update(path: "tracker/smartaf", fields: ["data": data, "app": "SmartAF macOS"], mask: ["data", "app"])])
        progressDirty = false
    }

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

    func sources(for topic: Topic) -> [ContentSource] {
        (topic.sources + (progress.addedSources[topic.id] ?? [])).filter { !progress.hiddenSources.contains($0.id) }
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
            for await (id, items) in group {
                if let items, !items.isEmpty { feedItems[id] = items }
            }
        }
        // remember resolved YouTube channel ids
        for s in sources(for: topic) where s.kind == .youtube && channelIDs[s.value] == nil {
            if let id = await Self.resolveChannel(s.value) { channelIDs[s.value] = id }
        }
        DiskStore.save(channelIDs, "channels")
        DiskStore.save(feedItems, "feeds")
    }

    func items(for topic: Topic, videos: Bool) -> [FeedItem] {
        sources(for: topic).filter { ($0.kind == .youtube) == videos }
            .flatMap { feedItems[$0.id] ?? [] }
            .filter { !YouTube.isShort($0) }
            .sorted { ($0.published ?? .distantPast) > ($1.published ?? .distantPast) }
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
        case .youtube:
            var id = knownChannel
            if id == nil { id = await resolveChannel(s.value) }
            guard let id else { return nil }
            url = YouTube.feedURL(channelID: id)
        }
        var req = URLRequest(url: url)
        req.setValue("SmartAF/1.0 (macOS feed reader)", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return FeedParser.parse(data, sourceName: s.name, isVideo: s.kind == .youtube)
    }

    func saveSettings() { DiskStore.save(settings, "settings") }

    /// Cards grouped for the topic pages
    func cards(for topic: Topic) -> [Card] { cards.filter { topic.cardCategories.contains($0.categoryKey) } }
}
