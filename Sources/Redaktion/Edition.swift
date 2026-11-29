import Foundation
import SmartAFCore

/// The finished news edition the Redaktion writes (users/{uid}/tracker/news, field "data" = this as JSON).
/// See docs/redaktion.md.
struct Edition: Codable {
    struct Outlet: Codable {
        var name: String
        var title: String
        var url: String
        var country: String?
        /// 1…5 from surveys and press-council data (data/outlets.json), nil = no data
        var trust: Double?
        /// "links" … "rechts" from an outside rating, nil = unrated or unpolitical
        var leaning: String?
        var paid: Bool?
    }
    struct Story: Codable {
        var id: String
        var title: String
        var teaser: String
        var url: String
        var source: String
        var published: String?
        var image: String?
        var outlets: [Outlet]
        /// Independent outlets reporting it
        var count: Int
        var region: String
        var country: String?
        var topic: String
        var ressort: String
        /// Shown by default: ≥ 2 outlets or Austria; Sport only when filtered
        var relevant: Bool
        var importance: Double
        /// Android's finer facets (same on both phones and later the Mac): all regions a story is about
        var regions: [String]
        /// One of: Politik, Wirtschaft, Wissenschaft, Technik, Klima & Umwelt, Gesundheit, Kultur, Sport, Panorama
        var theme: String
        /// Country of the lead outlet (AT, DE, CH, GB, US, FR …)
        var mediaCountry: String
        /// Celebrities / royals: only when asked for
        var celebrity: Bool?
        /// Sport results, weather, police briefs, tickers
        var lowValue: Bool?
        /// Many outlets within the last 3 hours, or marked as breaking news
        var breaking: Bool?
    }
    var version: Int
    var updated: String
    var hours: Int
    var sources: Int
    var stories: [Story]
}

/// The Mac's news rules (NewsSite.swift NewsFacets, without the on-device labels), kept here so the Mac stays untouched
enum Redaktion {
    static func parseConnect(_ raw: String) -> (token: String, uid: String?)? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["smartaf:", "neugier:"] where s.hasPrefix(prefix) { s = String(s.dropFirst(prefix.count)) }
        if let data = Data(base64Encoded: s), let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let r = json["r"] as? String {
            return (r, json["u"] as? String)
        }
        if s.count > 40, !s.contains(" ") { return (s, nil) }
        return nil
    }

    static func country(_ source: String) -> String? {
        OutletCatalog.shared.outlet(for: source)?.country ?? Outlets.info(source)?.country
    }

    static func region(country c: String?, ressort: Ressort) -> String {
        switch ressort {
        case .europa: return "Europa"
        case .welt: return c == "US" ? "USA" : "Welt"
        case .dach: return c == "AT" ? "Österreich" : (c == "DE" ? "Deutschland" : (c == "US" ? "USA" : "Welt"))
        default: return c == "AT" ? "Österreich" : (c == "DE" ? "Deutschland" : (c == "US" ? "USA" : (c == "GB" ? "Europa" : "Welt")))
        }
    }

    static func topic(_ f: FeedItem, ressort: Ressort) -> String {
        if f.sourceName.lowercased().contains("sport") { return "Sport" }
        switch ressort {
        case .wirtschaft: return "Wirtschaft"
        case .wissen: return "Wissenschaft"
        case .gesundheit: return "Gesundheit"
        case .kultur: return "Kultur"
        default: return NewsTopic.fallback(title: f.title, summary: f.summary)
        }
    }

    static func short(_ s: String, _ n: Int) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count > n else { return t }
        let cut = t.prefix(n)
        return (cut.range(of: " ", options: .backwards).map { String(cut[..<$0.lowerBound]) } ?? String(cut)) + " …"
    }

    /// og:image / twitter:image of an article page (only the image metadata, never the text)
    static func metaImage(_ html: String) -> String? {
        for pattern in ["property=\"og:image\"[^>]*content=\"([^\"]+)\"", "content=\"([^\"]+)\"[^>]*property=\"og:image\"",
                        "name=\"twitter:image\"[^>]*content=\"([^\"]+)\""] {
            if let r = html.range(of: pattern, options: .regularExpression) {
                let tag = String(html[r])
                if let c = tag.range(of: "content=\"([^\"]+)\"", options: .regularExpression) {
                    let found = String(tag[c].dropFirst(9).dropLast()).replacingOccurrences(of: "&amp;", with: "&")
                    if found.hasPrefix("http") { return found }
                }
            }
        }
        return nil
    }
}
