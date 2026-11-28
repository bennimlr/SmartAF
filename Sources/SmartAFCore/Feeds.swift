import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

public struct FeedItem: Codable, Hashable, Identifiable, Sendable {
    public var id: String { link }
    public var title: String
    public var link: String
    public var summary: String
    public var published: Date?
    public var imageURL: String?
    public var sourceName: String
    public var isVideo: Bool
    /// Chapter marks found in a video description (kept apart from the preview)
    public var chapters: [Chapter]? = nil
    /// Podcast episode: the audio file (enclosure) and its length in seconds
    public var audioURL: String? = nil
    public var duration: Int? = nil
    /// From a subscription source ("Abo")
    public var paid: Bool? = nil
    /// Id of the ContentSource this came from
    public var sourceID: String? = nil
    /// Word count of the full text, when the feed carries it (for reading time)
    public var words: Int? = nil
    /// Podcasting 2.0 chapters file
    public var chaptersURL: String? = nil

    public init(title: String, link: String, summary: String, published: Date?, imageURL: String?, sourceName: String, isVideo: Bool,
                chapters: [Chapter]? = nil, audioURL: String? = nil, duration: Int? = nil, paid: Bool? = nil, sourceID: String? = nil,
                words: Int? = nil, chaptersURL: String? = nil) {
        self.title = title; self.link = link; self.summary = summary; self.published = published; self.imageURL = imageURL
        self.sourceName = sourceName; self.isVideo = isVideo; self.chapters = chapters; self.audioURL = audioURL; self.duration = duration
        self.paid = paid; self.sourceID = sourceID; self.words = words; self.chaptersURL = chaptersURL
    }

    public var isPodcast: Bool { audioURL != nil }
    public var isPaid: Bool { paid ?? false }
}

/// Parses RSS 2.0 and Atom (YouTube channel feeds are Atom).
public final class FeedParser: NSObject, XMLParserDelegate {
    private var items: [FeedItem] = []
    private var current: [String: String]?
    private var text = ""
    private let sourceName: String
    private let isVideo: Bool

    public init(sourceName: String, isVideo: Bool) {
        self.sourceName = sourceName
        self.isVideo = isVideo
    }

    /// Feeds like podcasts can have thousands of entries; only the newest are kept
    public static let maxItems = 60

    public static func parse(_ data: Data, sourceName: String, isVideo: Bool) -> [FeedItem] {
        let p = FeedParser(sourceName: sourceName, isVideo: isVideo)
        let x = XMLParser(data: data)
        x.delegate = p
        x.parse()
        return p.items
    }

    public func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName q: String?, attributes a: [String: String] = [:]) {
        text = ""
        if name == "item" || name == "entry" { current = [:]; return }
        guard current != nil else { return }
        if name == "link", let href = a["href"], (a["rel"] ?? "alternate") == "alternate" { current?["link"] = href }
        if name == "enclosure", let url = a["url"], Self.isAudio(url: url, type: a["type"]) { current?["audio"] = url }
        if name == "itunes:image", let href = a["href"], current?["image"] == nil { current?["image"] = href }
        if name == "podcast:chapters", let url = a["url"] { current?["chapters"] = url }
        if name == "media:thumbnail" || name == "media:content" || name == "enclosure", let url = a["url"],
           (a["type"] ?? "image").hasPrefix("image") || name == "media:thumbnail" {
            if current?["image"] == nil { current?["image"] = url }
        }
    }

    public func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
    public func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) { text += String(data: CDATABlock, encoding: .utf8) ?? "" }

    public func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName q: String?) {
        guard current != nil else { return }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "title": if current?["title"] == nil { current?["title"] = t }
        case "link": if current?["link"] == nil, !t.isEmpty { current?["link"] = t }
        case "description", "summary", "media:description", "content:encoded":
            if current?["summary"] == nil || name == "media:description" { current?["summary"] = t }
            if name == "content:encoded" { current?["words"] = String(ReadingTime.words(Self.plainText(t))) }
        case "pubDate", "published", "updated", "dc:date": if current?["date"] == nil { current?["date"] = t }
        case "itunes:duration": current?["duration"] = t
        case "content": current?["words"] = String(ReadingTime.words(Self.plainText(t)))
        case "item", "entry":
            if let c = current, let title = c["title"], let link = c["link"] {
                var summary = String(Self.plainText(c["summary"] ?? "").prefix(400))
                var chapters: [Chapter]?
                if isVideo || c["audio"] != nil {
                    // YouTube / podcast descriptions: only the creator's own words, no sponsor reads or links
                    let cleaned = DescriptionCleaner.clean(c["summary"] ?? "")
                    summary = cleaned.preview
                    chapters = cleaned.chapters.isEmpty ? nil : cleaned.chapters
                }
                items.append(FeedItem(title: Self.plainText(title), link: link, summary: summary,
                                      published: Self.date(c["date"]), imageURL: c["image"] ?? Self.firstImage(c["summary"] ?? ""),
                                      sourceName: sourceName, isVideo: isVideo, chapters: chapters,
                                      audioURL: c["audio"], duration: Self.seconds(c["duration"]),
                                      words: c["words"].flatMap { Int($0) }.flatMap { $0 >= 150 ? $0 : nil }, chaptersURL: c["chapters"]))
            } else if let c = current, let title = c["title"], let audio = c["audio"] {
                // podcast episodes without a web page: the audio file is the link
                items.append(FeedItem(title: Self.plainText(title), link: audio, summary: DescriptionCleaner.preview(c["summary"] ?? ""),
                                      published: Self.date(c["date"]), imageURL: c["image"], sourceName: sourceName, isVideo: false,
                                      chapters: { let ch = DescriptionCleaner.clean(c["summary"] ?? "").chapters; return ch.isEmpty ? nil : ch }(),
                                      audioURL: audio, duration: Self.seconds(c["duration"]), chaptersURL: c["chapters"]))
            }
            current = nil
            if items.count >= Self.maxItems { parser.abortParsing() }
        default: break
        }
        text = ""
    }

    static func isAudio(url: String, type: String?) -> Bool {
        if let type { return type.hasPrefix("audio") }
        let path = (URL(string: url)?.path ?? url).lowercased()
        return [".mp3", ".m4a", ".aac", ".ogg", ".opus"].contains { path.hasSuffix($0) }
    }

    /// itunes:duration is "3600", "59:30" or "1:02:03"
    public static func seconds(_ s: String?) -> Int? {
        guard let s = s?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        let parts = s.split(separator: ":").map { Double($0) }
        guard !parts.contains(where: { $0 == nil }) else { return nil }
        let total = parts.compactMap { $0 }.reduce(0) { $0 * 60 + $1 }
        return total > 0 ? Int(total) : nil
    }

    public static func plainText(_ html: String) -> String {
        var s = html.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        for (k, v) in ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&#8217;": "’", "&nbsp;": " ", "&#8220;": "“", "&#8221;": "”", "&#8211;": "–"] {
            s = s.replacingOccurrences(of: k, with: v)
        }
        return s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    static func firstImage(_ html: String) -> String? {
        guard let r = html.range(of: "<img[^>]+src=\"([^\"]+)\"", options: .regularExpression) else { return nil }
        let tag = String(html[r])
        guard let s = tag.range(of: "src=\"") else { return nil }
        return String(tag[s.upperBound...].prefix { $0 != "\"" })
    }

    static func date(_ s: String?) -> Date? {
        guard let s else { return nil }
        let iso = ISO8601DateFormatter()
        if let d = iso.date(from: s) { return d }
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: s) { return d }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        for fmt in ["EEE, dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm:ss zzz", "dd MMM yyyy HH:mm:ss Z", "yyyy-MM-dd"] {
            f.dateFormat = fmt
            if let d = f.date(from: s) { return d }
        }
        return nil
    }
}

public enum YouTube {
    /// Channel id from a channel page (https://www.youtube.com/@handle)
    public static func channelID(fromPage html: String) -> String? {
        for pattern in ["\"externalId\":\"(UC[0-9A-Za-z_-]{22})\"", "channel_id=(UC[0-9A-Za-z_-]{22})", "\"channelId\":\"(UC[0-9A-Za-z_-]{22})\"", "/channel/(UC[0-9A-Za-z_-]{22})"] {
            if let r = html.range(of: pattern, options: .regularExpression) {
                let m = String(html[r])
                if let u = m.range(of: "UC[0-9A-Za-z_-]{22}", options: .regularExpression) { return String(m[u]) }
            }
        }
        return nil
    }

    public static func feedURL(channelID: String) -> URL {
        URL(string: "https://www.youtube.com/feeds/videos.xml?channel_id=\(channelID)")!
    }

    /// Shorts are left out: the app is for real explanations
    public static func isShort(_ item: FeedItem) -> Bool { item.link.contains("/shorts/") }
}
