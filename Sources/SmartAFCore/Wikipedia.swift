import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The lead section of a Wikipedia article – written and reviewed by people.
public struct ArticleSummary: Codable, Hashable, Identifiable, Sendable {
    public var id: String { "\(lang):\(title)" }
    public var title: String
    public var displayTitle: String
    public var description: String?
    public var extract: String
    public var thumbnail: String?
    public var url: String
    public var lang: String
    /// English title (key in the vital articles list), to remember what was seen
    public var enTitle: String
}

public struct OnThisDay: Codable, Hashable, Identifiable, Sendable {
    public var id: String { "\(year)-\(text.prefix(30))" }
    public var year: Int
    public var text: String
    public var article: ArticleSummary?
}

public struct FeaturedDay: Codable, Sendable {
    public var article: ArticleSummary?
    public var onThisDay: [OnThisDay]
    public var imageTitle: String?
    public var imageURL: String?
    public var imageCredit: String?
}

public enum Wikipedia {
    static let userAgent = "SmartAF/1.0 (personal learning app for macOS)"

    static func get(_ url: URL, session: URLSession) async throws -> Any {
        var req = URLRequest(url: url)
        req.setValue(userAgent, forHTTPHeaderField: "Api-User-Agent")
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await session.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONSerialization.jsonObject(with: data)
    }

    static func api(_ lang: String, _ params: [String: String]) -> URL {
        var c = URLComponents(string: "https://\(lang).wikipedia.org/w/api.php")!
        c.queryItems = (params.merging(["format": "json", "formatversion": "2"]) { a, _ in a }).map { URLQueryItem(name: $0.key, value: $0.value) }
        return c.url!
    }

    /// All article titles of a "Vital articles" section, e.g. level 5 "History". Sections can be split
    /// into subpages; those are found via their common prefix. Wikipedia moved the lists from
    /// "Vital articles/Level/5/…" to "Vital articles/Level 5/…" (the old names are only redirects now),
    /// so the current name is tried first and the old one is kept as a fallback.
    public static func vitalArticles(level: Int, section: String, session: URLSession = .shared) async throws -> [String] {
        var pages: [String] = []
        for prefix in vitalPrefixes(level: level, section: section) {
            var found: [String] = []
            var cont: String?
            repeat {
                var p = ["action": "query", "list": "allpages", "apnamespace": "4", "apprefix": prefix,
                         "apfilterredir": "nonredirects", "aplimit": "max"]
                if let cont { p["apcontinue"] = cont }
                let json = try await get(api("en", p), session: session) as? [String: Any]
                let list = ((json?["query"] as? [String: Any])?["allpages"] as? [[String: Any]]) ?? []
                found += list.compactMap { $0["title"] as? String }
                cont = (json?["continue"] as? [String: Any])?["apcontinue"] as? String
            } while cont != nil
            pages = sectionPages(found, prefix: prefix)
            if !pages.isEmpty { break }
        }
        if pages.isEmpty { pages = ["Wikipedia:" + vitalPrefixes(level: level, section: section)[0]] }

        var titles = Set<String>()
        for page in pages.prefix(40) {
            var plcont: String?
            repeat {
                var p = ["action": "query", "prop": "links", "titles": page, "redirects": "1", "plnamespace": "0", "pllimit": "max"]
                if let plcont { p["plcontinue"] = plcont }
                let json = try await get(api("en", p), session: session) as? [String: Any]
                let qp = ((json?["query"] as? [String: Any])?["pages"] as? [[String: Any]]) ?? []
                for pg in qp { for l in pg["links"] as? [[String: Any]] ?? [] { if let t = l["title"] as? String { titles.insert(t) } } }
                plcont = (json?["continue"] as? [String: Any])?["plcontinue"] as? String
            } while plcont != nil
        }
        return titles.sorted()
    }

    /// Page-name prefixes of a vital articles section: current naming first, then the old one
    static func vitalPrefixes(level: Int, section: String) -> [String] {
        ["Vital articles/Level \(level)/\(section)", "Vital articles/Level/\(level)/\(section)"]
    }

    /// Keeps the section page itself and its subpages, but not other sections that merely start with
    /// the same words (e.g. "History and geography" when looking for "History").
    static func sectionPages(_ titles: [String], prefix: String) -> [String] {
        let base = "Wikipedia:" + prefix
        return titles.filter { $0 == base || $0.hasPrefix(base + "/") }
    }

    /// German title of an English article, if there is one
    public static func germanTitle(of enTitle: String, session: URLSession = .shared) async -> String? {
        let p = ["action": "query", "prop": "langlinks", "titles": enTitle, "lllang": "de", "redirects": "1"]
        guard let json = try? await get(api("en", p), session: session) as? [String: Any],
              let pages = (json["query"] as? [String: Any])?["pages"] as? [[String: Any]],
              let ll = pages.first?["langlinks"] as? [[String: Any]] else { return nil }
        return ll.first?["title"] as? String
    }

    public static func summary(title: String, lang: String, enTitle: String? = nil, session: URLSession = .shared) async throws -> ArticleSummary {
        let path = title.replacingOccurrences(of: " ", with: "_").addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#"))) ?? title
        let json = try await get(URL(string: "https://\(lang).wikipedia.org/api/rest_v1/page/summary/\(path)")!, session: session)
        guard let s = parseSummary(json as? [String: Any] ?? [:], lang: lang, enTitle: enTitle ?? title) else { throw URLError(.cannotParseResponse) }
        return s
    }

    static func parseSummary(_ j: [String: Any], lang: String, enTitle: String) -> ArticleSummary? {
        guard let title = j["title"] as? String, let extract = j["extract"] as? String, !extract.isEmpty else { return nil }
        let display = FeedParser.plainText(j["displaytitle"] as? String ?? title)
        let url = ((j["content_urls"] as? [String: Any])?["desktop"] as? [String: Any])?["page"] as? String
            ?? "https://\(lang).wikipedia.org/wiki/\(title.replacingOccurrences(of: " ", with: "_"))"
        let thumb = ((j["originalimage"] as? [String: Any]) ?? (j["thumbnail"] as? [String: Any]))?["source"] as? String
        return ArticleSummary(title: title, displayTitle: display, description: j["description"] as? String, extract: extract,
                              thumbnail: thumb, url: url, lang: lang, enTitle: enTitle)
    }

    /// Article of the day, picture of the day and "on this day" from Wikipedia's daily feed
    public static func featured(day: String, lang: String, session: URLSession = .shared) async throws -> FeaturedDay {
        let ymd = day.replacingOccurrences(of: "-", with: "/")
        let json = try await get(URL(string: "https://\(lang).wikipedia.org/api/rest_v1/feed/featured/\(ymd)")!, session: session) as? [String: Any] ?? [:]
        let tfa = (json["tfa"] as? [String: Any]).flatMap { parseSummary($0, lang: lang, enTitle: $0["title"] as? String ?? "") }
        let events = (json["onthisday"] as? [[String: Any]] ?? []).compactMap { e -> OnThisDay? in
            guard let text = e["text"] as? String, let year = e["year"] as? Int else { return nil }
            let page = (e["pages"] as? [[String: Any]])?.first.flatMap { parseSummary($0, lang: lang, enTitle: $0["title"] as? String ?? "") }
            return OnThisDay(year: year, text: text, article: page)
        }
        let image = json["image"] as? [String: Any]
        let imgURL = ((image?["image"] as? [String: Any]) ?? (image?["thumbnail"] as? [String: Any]))?["source"] as? String
        let credit = ((image?["artist"] as? [String: Any])?["text"] as? String).map { FeedParser.plainText($0) }
        let imgDesc = ((image?["description"] as? [String: Any])?["text"] as? String).map { FeedParser.plainText($0) }
        return FeaturedDay(article: tfa, onThisDay: events, imageTitle: imgDesc, imageURL: imgURL, imageCredit: credit)
    }
}
