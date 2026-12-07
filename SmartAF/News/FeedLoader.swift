import Foundation

/// Lädt alle Feeds parallel. Ein langsamer oder kaputter Feed hält die anderen nicht auf.
struct FeedLoader {
    struct Result { let articles: [Article]; let failed: [String] }

    var session: URLSession = .shared
    var timeout: TimeInterval = 8
    /// Meldungen älter als das werden verworfen
    var maxAge: TimeInterval = 3 * 24 * 3600

    func load(_ feeds: [Feed], now: Date = .now) async -> Result {
        await withTaskGroup(of: (String, [Article]?).self) { group in
            for feed in feeds {
                group.addTask { (feed.id, await load(feed, now: now)) }
            }
            var all: [Article] = []
            var failed: [String] = []
            for await (id, articles) in group {
                if let articles { all += articles } else { failed.append(id) }
            }
            return Result(articles: all, failed: failed)
        }
    }

    func load(_ feed: Feed, now: Date) async -> [Article]? {
        var req = URLRequest(url: feed.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 15_0) SmartAF/1.0", forHTTPHeaderField: "User-Agent")
        req.setValue("application/rss+xml, application/atom+xml, application/xml, text/xml", forHTTPHeaderField: "Accept")
        guard let (data, resp) = try? await session.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode ?? 0 < 400 else { return nil }
        let entries = FeedParser.parse(data)
        if entries.isEmpty { return nil }
        return Self.articles(from: entries, feed: feed, now: now, maxAge: maxAge)
    }

    static func articles(from entries: [FeedParser.Entry], feed: Feed, now: Date, maxAge: TimeInterval) -> [Article] {
        entries.compactMap { e in
            var title = Plain.plain(e.title, limit: 300)
            // Google-News-Feeds (für Agenturen ohne eigenen Feed) hängen „ - Reuters“ an den Titel
            if feed.url.host() == "news.google.com", let r = title.range(of: " - ", options: .backwards) {
                title = String(title[..<r.lowerBound])
            }
            let summary = feed.url.host() == "news.google.com" ? "" : Plain.plain(e.summary)
            guard !title.isEmpty, let link = URL(string: e.link.trimmingCharacters(in: .whitespaces)), link.scheme?.hasPrefix("http") == true else { return nil }
            // Ohne Datum: einen halben Tag alt, damit solche Einträge nicht ganz oben landen
            let date = min(e.date ?? now.addingTimeInterval(-12 * 3600), now)
            guard now.timeIntervalSince(date) <= maxAge else { return nil }
            var image = e.image.flatMap { URL(string: $0.replacingOccurrences(of: "&amp;", with: "&")) }
            if image?.scheme == "http" { image = URL(string: "https" + image!.absoluteString.dropFirst(4)) }
            image = image.map(ImageSize.larger)
            return Article(id: Plain.canonical(link.absoluteString), title: title, summary: summary,
                           link: link, published: date, imageURL: image, feedID: feed.id, outletID: feed.outlet,
                           topic: feed.topic, language: feed.language, scope: feed.scope)
        }
    }
}
