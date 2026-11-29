import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Finds podcasts and their open RSS feeds with Apple's free iTunes Search API (no API key needed).
public enum PodcastDirectory {
    public struct Result: Identifiable, Hashable, Sendable {
        public var id: String { feedURL }
        public var name: String
        public var artist: String
        public var feedURL: String
        public var artwork: URL?
    }

    public static func searchURL(_ term: String, country: String = "DE") -> URL {
        var c = URLComponents(string: "https://itunes.apple.com/search")!
        c.queryItems = [.init(name: "media", value: "podcast"), .init(name: "entity", value: "podcast"),
                        .init(name: "term", value: term), .init(name: "limit", value: "15"), .init(name: "country", value: country)]
        return c.url!
    }

    public static func search(_ term: String, session: URLSession = .shared) async throws -> [Result] {
        let (data, _) = try await session.data(from: searchURL(term))
        return parse(data)
    }

    /// Only results that have a feed URL can be added
    public static func parse(_ data: Data) -> [Result] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = json["results"] as? [[String: Any]] else { return [] }
        var seen = Set<String>()
        return results.compactMap { r in
            guard let feed = r["feedUrl"] as? String, !feed.isEmpty, seen.insert(feed).inserted,
                  let name = r["collectionName"] as? String else { return nil }
            let art = (r["artworkUrl100"] as? String) ?? (r["artworkUrl60"] as? String)
            return Result(name: name, artist: r["artistName"] as? String ?? "", feedURL: feed, artwork: art.flatMap(URL.init(string:)))
        }
    }
}
