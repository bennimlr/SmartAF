import Foundation

/// Liest RSS 2.0, RSS 1.0 (RDF) und Atom. Gibt rohe Einträge zurück.
final class FeedParser: NSObject, XMLParserDelegate {
    struct Entry: Equatable {
        var title = ""
        var link = ""
        var summary = ""
        var date: Date?
        var image: String?
        /// Breite des gewählten Bildes laut Feed (0 = unbekannt)
        var imageWidth = 0
        /// Podcast: Audiodatei und mitgeliefertes Transkript
        var audio: String?
        var transcript: String?
    }

    static func parse(_ data: Data) -> [Entry] {
        let p = FeedParser()
        let x = XMLParser(data: data)
        x.shouldProcessNamespaces = false
        x.delegate = p
        x.parse()
        return p.entries
    }

    private var entries: [Entry] = []
    private var current: Entry?
    private var text = ""
    private var inItemImage = false

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String] = [:]) {
        text = ""
        switch name {
        case "item", "entry":
            current = Entry()
        case "link" where current != nil:
            // Atom: <link rel="alternate" href="…"/>
            if let href = a["href"], (a["rel"] ?? "alternate") == "alternate", current!.link.isEmpty { current!.link = href }
        case "media:content", "media:thumbnail":
            if current != nil, let u = a["url"], (a["medium"] ?? "image") == "image" || (a["type"] ?? "").hasPrefix("image") || name == "media:thumbnail" {
                // Das größte angebotene Bild nehmen; ohne Breitenangabe zählt media:content vor dem Vorschaubild
                let w = Int(a["width"] ?? "") ?? 0
                let better = current!.image == nil || w > current!.imageWidth || (w == 0 && current!.imageWidth == 0 && name == "media:content")
                if better { current!.image = u; current!.imageWidth = w }
            }
        case "enclosure":
            if current != nil, let u = a["url"] {
                let type = a["type"] ?? ""
                if type.hasPrefix("image"), current!.image == nil { current!.image = u }
                if type.hasPrefix("audio") || u.lowercased().contains(".mp3") || u.lowercased().contains(".m4a") { current!.audio = u }
            }
        case "podcast:transcript":
            // Bevorzugt VTT/SRT/JSON mit Zeitangaben
            if current != nil, let u = a["url"] {
                let type = (a["type"] ?? "").lowercased()
                let timed = type.contains("vtt") || type.contains("srt") || type.contains("json")
                if current!.transcript == nil || timed { current!.transcript = u }
            }
        case "itunes:image":
            if current != nil, let u = a["href"], current!.image == nil { current!.image = u }
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, foundCDATA block: Data) {
        if let s = String(data: block, encoding: .utf8) { text += s }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        guard current != nil else { return }
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "title": if current!.title.isEmpty { current!.title = value }
        case "link": if current!.link.isEmpty, !value.isEmpty { current!.link = value }
        case "guid": if current!.link.isEmpty, value.hasPrefix("http") { current!.link = value }
        case "description", "summary", "content", "content:encoded":
            if current!.image == nil { current!.image = Self.firstImage(in: value) }
            if current!.summary.isEmpty || (name == "description" && !value.isEmpty) { current!.summary = value }
        case "pubDate", "dc:date", "published", "updated":
            if current!.date == nil || name == "published" { current!.date = Self.date(value) ?? current!.date }
        case "item", "entry":
            entries.append(current!)
            current = nil
        default: break
        }
        text = ""
    }

    // MARK: Hilfen

    static func firstImage(in html: String) -> String? {
        guard let r = html.range(of: #"<img[^>]+src=["']([^"']+)["']"#, options: .regularExpression) else { return nil }
        let tag = String(html[r])
        guard let s = tag.range(of: #"src=["']([^"']+)"#, options: .regularExpression) else { return nil }
        return String(tag[s].dropFirst(5))
    }

    private static let rfc822: [DateFormatter] = [
        "EEE, dd MMM yyyy HH:mm:ss zzz", "EEE, dd MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm:ss zzz",
        "EEE, d MMM yyyy HH:mm:ss Z", "dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm zzz", "EEE, dd MMM yyyy HH:mm Z",
    ].map { f in
        let d = DateFormatter()
        d.locale = Locale(identifier: "en_US_POSIX")
        d.dateFormat = f
        return d
    }

    static func date(_ s: String) -> Date? {
        let s = s.trimmingCharacters(in: .whitespaces)
        if s.isEmpty { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: s) { return d }
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: s) { return d }
        for f in rfc822 { if let d = f.date(from: s) { return d } }
        return nil
    }
}

enum Plain {
    /// HTML-Tags und Entities entfernen, Leerraum zusammenfassen, auf `limit` Zeichen kürzen.
    static func plain(_ html: String, limit: Int = 320) -> String {
        var s = html.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
        let entities = ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&nbsp;": " ",
                        "&#8217;": "’", "&#8216;": "‘", "&#8220;": "“", "&#8221;": "”", "&#8211;": "–", "&#8212;": "—",
                        "&hellip;": "…", "&ndash;": "–", "&mdash;": "—", "&rsquo;": "’", "&lsquo;": "‘", "&ldquo;": "“", "&rdquo;": "”",
                        "&auml;": "ä", "&ouml;": "ö", "&uuml;": "ü", "&Auml;": "Ä", "&Ouml;": "Ö", "&Uuml;": "Ü", "&szlig;": "ß"]
        for (k, v) in entities { s = s.replacingOccurrences(of: k, with: v) }
        s = s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        if s.count > limit {
            let cut = s.prefix(limit)
            s = (cut.range(of: " ", options: .backwards).map { String(cut[..<$0.lowerBound]) } ?? String(cut)) + " …"
        }
        return s
    }

    /// Link ohne Tracking-Parameter als stabile ID.
    static func canonical(_ link: String) -> String {
        guard var c = URLComponents(string: link) else { return link }
        c.fragment = nil
        c.queryItems = c.queryItems?.filter { q in !(q.name.hasPrefix("utm_") || ["at_medium", "at_campaign", "ref", "smid", "partner", "emc", "xtor", "wt_mc"].contains(q.name)) }
        if c.queryItems?.isEmpty == true { c.queryItems = nil }
        c.scheme = "https"
        return c.string ?? link
    }
}
