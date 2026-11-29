import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// One row of the source management: a built-in or own source with its effective topic and state
public struct SourceEntry: Identifiable, Hashable, Sendable {
    public var source: ContentSource
    public var topicId: String
    public var defaultTopicId: String
    public var builtIn: Bool
    public var enabled: Bool
    public var id: String { source.id }
}

/// Everything about the list of sources that does not need the UI (testable)
public enum SourceCatalog {
    /// All sources: built-in ones of every topic plus your own, each with its effective topic
    public static func entries(_ p: LearnProgress) -> [SourceEntry] {
        var out: [SourceEntry] = []
        var seen = Set<String>()
        for t in Topics.all {
            for s in t.sources where seen.insert(s.id).inserted {
                out.append(SourceEntry(source: s, topicId: p.topicOverrides[s.id] ?? t.id, defaultTopicId: t.id, builtIn: true,
                                       enabled: isEnabled(s, p)))
            }
        }
        for (topic, list) in p.addedSources.sorted(by: { $0.key < $1.key }) {
            for s in list where seen.insert(s.id).inserted {
                out.append(SourceEntry(source: s, topicId: p.topicOverrides[s.id] ?? topic, defaultTopicId: topic, builtIn: false,
                                       enabled: isEnabled(s, p)))
            }
        }
        return out
    }

    public static func isEnabled(_ s: ContentSource, _ p: LearnProgress) -> Bool {
        s.optional ? p.enabledSources.contains(s.id) : !p.hiddenSources.contains(s.id)
    }

    /// Sources shown on a topic page (effective topic, switched on)
    public static func sources(for topicId: String, _ p: LearnProgress, includeOff: Bool = false) -> [ContentSource] {
        entries(p).filter { $0.topicId == topicId && (includeOff || $0.enabled) }.map(\.source)
    }

    /// Move a source to another topic (stored as an override; back to its own topic removes the override)
    public static func setTopic(_ topicId: String, for entry: SourceEntry, in p: inout LearnProgress) {
        if topicId == entry.defaultTopicId { p.topicOverrides[entry.id] = nil } else { p.topicOverrides[entry.id] = topicId }
        p.updatedAt = Date().timeIntervalSince1970 * 1000
    }

    /// "Standard wiederherstellen": built-in sources back to their defaults (own sources stay)
    public static func restoreDefaults(_ p: inout LearnProgress) {
        p.hiddenSources = []
        p.enabledSources = []
        let own = Set(p.addedSources.values.flatMap { $0 }.map(\.id))
        p.topicOverrides = p.topicOverrides.filter { own.contains($0.key) }
        p.updatedAt = Date().timeIntervalSince1970 * 1000
    }

    // MARK: adding

    public enum Input: Equatable, Sendable {
        case feed(URL)
        case youtubeHandle(String)
        case youtubeChannel(String)
        case search(String)
    }

    /// One field for everything: feed URL, @handle, YouTube channel URL, or a podcast name to search
    public static func detect(_ raw: String) -> Input? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if s.hasPrefix("@"), s.count > 1, !s.contains(" ") { return .youtubeHandle(String(s.dropFirst())) }
        let withScheme = s.contains("://") ? s : (s.contains(".") && !s.contains(" ") ? "https://" + s : s)
        if let url = URL(string: withScheme), let host = url.host?.lowercased(), url.scheme?.hasPrefix("http") == true {
            if host.hasSuffix("youtube.com") || host == "youtu.be" {
                let parts = url.path.split(separator: "/").map(String.init)
                if let first = parts.first, first.hasPrefix("@") { return .youtubeHandle(String(first.dropFirst())) }
                if parts.first == "channel", parts.count > 1 { return .youtubeChannel(parts[1]) }
                if url.path.hasPrefix("/feeds/videos.xml"),
                   let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "channel_id" })?.value {
                    return .youtubeChannel(id)
                }
                if parts.first == "c" || parts.first == "user", parts.count > 1 { return .youtubeHandle(parts[1]) }
                return nil
            }
            return .feed(url)
        }
        return .search(s)
    }

    /// Channel title of an RSS/Atom feed (for naming a new source)
    public static func feedTitle(_ data: Data) -> String? {
        guard let xml = String(data: data.prefix(20000), encoding: .utf8),
              let r = xml.range(of: "<title[^>]*>(.*?)</title>", options: [.regularExpression]) else { return nil }
        let t = FeedParser.plainText(String(xml[r]).replacingOccurrences(of: "<!\\[CDATA\\[|\\]\\]>", with: "", options: .regularExpression))
        return t.isEmpty ? nil : t
    }

    // MARK: OPML

    public static func opml(_ entries: [SourceEntry], channelIDs: [String: String]) -> String {
        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "\"", with: "&quot;")
                .replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        }
        var lines = ["<?xml version=\"1.0\" encoding=\"UTF-8\"?>", "<opml version=\"2.0\">",
                     "  <head><title>SmartAF – Quellen</title></head>", "  <body>"]
        for t in Topics.all {
            let list = entries.filter { $0.topicId == t.id }
            guard !list.isEmpty else { continue }
            lines.append("    <outline text=\"\(esc(t.name))\" smartafTopic=\"\(t.id)\">")
            for e in list {
                let s = e.source
                let xmlUrl: String
                switch s.kind {
                case .feed, .podcast: xmlUrl = s.value
                case .youtube:
                    let id = s.value.hasPrefix("UC") && s.value.count == 24 ? s.value : (channelIDs[s.value] ?? "")
                    xmlUrl = id.isEmpty ? "" : YouTube.feedURL(channelID: id).absoluteString
                }
                var attrs = "type=\"rss\" text=\"\(esc(s.name))\" title=\"\(esc(s.name))\" smartafKind=\"\(s.kind.rawValue)\" language=\"\(s.language)\""
                if !xmlUrl.isEmpty { attrs += " xmlUrl=\"\(esc(xmlUrl))\"" }
                if s.kind == .youtube { attrs += " smartafHandle=\"\(esc(s.value))\"" }
                if s.paid { attrs += " smartafPaid=\"true\"" }
                if !e.enabled { attrs += " smartafOff=\"true\"" }
                lines.append("      <outline \(attrs)/>")
            }
            lines.append("    </outline>")
        }
        lines += ["  </body>", "</opml>"]
        return lines.joined(separator: "\n")
    }

    public struct Imported: Equatable, Sendable {
        public var source: ContentSource
        public var topicId: String
    }

    /// Reads an OPML file (from SmartAF or any feed reader). Topic from the parent outline or `smartafTopic`, else news.
    public static func parseOPML(_ data: Data) -> [Imported] {
        final class Delegate: NSObject, XMLParserDelegate {
            var topics: [String?] = []
            var out: [Imported] = []
            func parser(_ p: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String] = [:]) {
                guard name == "outline" else { return }
                let parentTopic = topics.last ?? nil
                let xmlUrl = a["xmlUrl"] ?? a["xmlurl"]
                let handle = a["smartafHandle"]
                guard xmlUrl != nil || handle != nil else {
                    // a folder: its topic (by id or by name)
                    let byID = a["smartafTopic"].flatMap { Topics.byID($0)?.id }
                    let label = a["text"] ?? a["title"] ?? ""
                    let byName = Topics.all.first { $0.name.caseInsensitiveCompare(label) == .orderedSame }?.id
                    topics.append(byID ?? byName ?? parentTopic)
                    return
                }
                topics.append(parentTopic)
                let name = a["title"] ?? a["text"] ?? xmlUrl ?? handle ?? ""
                let lang = a["language"] ?? "en"
                let kindRaw = a["smartafKind"] ?? (a["type"] == "podcast" ? "podcast" : "feed")
                var source: ContentSource
                if kindRaw == "youtube" || (xmlUrl ?? "").contains("youtube.com/feeds/videos.xml") {
                    let id = xmlUrl.flatMap { URLComponents(string: $0)?.queryItems?.first(where: { $0.name == "channel_id" })?.value }
                    guard let value = handle ?? id else { return }
                    source = ContentSource(kind: .youtube, value: value, name: name, language: lang)
                } else {
                    guard let url = xmlUrl else { return }
                    source = ContentSource(kind: kindRaw == "podcast" ? .podcast : .feed, value: url, name: name, language: lang)
                }
                if a["smartafPaid"] == "true" { source.paid = true }
                let topic = a["smartafTopic"].flatMap { Topics.byID($0)?.id } ?? parentTopic ?? "news"
                out.append(Imported(source: source, topicId: topic))
            }
            func parser(_ p: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
                if name == "outline", !topics.isEmpty { topics.removeLast() }
            }
        }
        let d = Delegate()
        let parser = XMLParser(data: data)
        parser.delegate = d
        parser.parse()
        return d.out
    }

    /// Adds imported sources that are not there yet; returns how many were new
    @discardableResult
    public static func importSources(_ list: [Imported], into p: inout LearnProgress) -> Int {
        var known = Set(entries(p).map(\.source.id))
        var n = 0
        for i in list where known.insert(i.source.id).inserted {
            var s = i.source
            s.optional = false
            p.addedSources[i.topicId, default: []].append(s)
            n += 1
        }
        if n > 0 { p.updatedAt = Date().timeIntervalSince1970 * 1000 }
        return n
    }
}

/// Subscription publishers for "Abos & Logins"
public struct Publisher: Identifiable, Hashable, Sendable {
    public var id: String { domain }
    public var name: String
    /// Cookie / website-data domain
    public var domain: String
    public var loginURL: URL
    /// Cookie names that only exist while logged in (if known)
    public var sessionCookies: [String]

    public static let all: [Publisher] = [
        Publisher(name: "Financial Times", domain: "ft.com", loginURL: URL(string: "https://accounts.ft.com/login")!, sessionCookies: ["FTSession_s", "FTSession"]),
        Publisher(name: "The Economist", domain: "economist.com", loginURL: URL(string: "https://www.economist.com/api/auth/login")!, sessionCookies: ["fcx_user", "hashed_contact_id", "fcx_contact_id"]),
        Publisher(name: "New York Times", domain: "nytimes.com", loginURL: URL(string: "https://myaccount.nytimes.com/auth/login")!, sessionCookies: ["NYT-S"]),
        Publisher(name: "Washington Post", domain: "washingtonpost.com", loginURL: URL(string: "https://www.washingtonpost.com/subscribe/signin/")!, sessionCookies: ["wapo_login_id", "wapo_secure_login_id"]),
        Publisher(name: "Süddeutsche Zeitung", domain: "sueddeutsche.de", loginURL: URL(string: "https://www.sueddeutsche.de/")!, sessionCookies: []),
        Publisher(name: "DER SPIEGEL", domain: "spiegel.de", loginURL: URL(string: "https://gruppenkonto.spiegel.de/anmelden.html")!, sessionCookies: []),
        Publisher(name: "DIE ZEIT", domain: "zeit.de", loginURL: URL(string: "https://meine.zeit.de/anmelden")!, sessionCookies: []),
        Publisher(name: "Der Standard", domain: "derstandard.at", loginURL: URL(string: "https://www.derstandard.at/")!, sessionCookies: []),
    ]

    public static func of(_ s: ContentSource) -> Publisher? {
        guard let host = URL(string: s.value)?.host?.lowercased() else { return nil }
        return all.first { host == $0.domain || host.hasSuffix("." + $0.domain) }
    }

    public func owns(cookieDomain: String) -> Bool {
        let d = cookieDomain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return d == domain || d.hasSuffix("." + domain)
    }

    public enum Session: Equatable, Sendable { case none, cookies(Int), loggedIn }

    /// Only looks at cookie names and domains – never at values
    public func session(cookies: [(name: String, domain: String)]) -> Session {
        let mine = cookies.filter { owns(cookieDomain: $0.domain) }
        if mine.isEmpty { return .none }
        if mine.contains(where: { sessionCookies.contains($0.name) }) { return .loggedIn }
        return .cookies(mine.count)
    }
}
