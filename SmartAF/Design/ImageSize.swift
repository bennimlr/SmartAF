import Foundation

/// Viele Feeds liefern nur kleine Vorschaubilder. Hier werden sie, wo das ohne Raten geht, gegen größere getauscht.
enum ImageSize {
    /// Bekannte Bildserver, deren URL die Breite enthält
    static func larger(_ url: URL) -> URL {
        let s = url.absoluteString
        // BBC: https://ichef.bbci.co.uk/ace/standard/240/… bzw. /news/240/… → 976 Pixel
        if url.host()?.hasSuffix("bbci.co.uk") == true,
           let r = s.range(of: #"/(standard|news|ws)/\d{2,3}/"#, options: .regularExpression) {
            let kind = s[r].split(separator: "/")[0]
            return URL(string: s.replacingCharacters(in: r, with: "/\(kind)/976/")) ?? url
        }
        return url
    }

    /// Hauptbild einer Artikelseite (og:image bzw. twitter:image), wie es auch beim Teilen gezeigt wird
    static func pageImage(in html: String, base: URL) -> URL? {
        let patterns = [
            #"<meta[^>]+(?:property|name)=["'](?:og:image(?::secure_url|:url)?|twitter:image(?::src)?)["'][^>]*content=["']([^"']+)["']"#,
            #"<meta[^>]+content=["']([^"']+)["'][^>]*(?:property|name)=["'](?:og:image(?::secure_url|:url)?|twitter:image(?::src)?)["']"#,
        ]
        for p in patterns {
            guard let re = try? NSRegularExpression(pattern: p, options: [.caseInsensitive]),
                  let m = re.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
                  let r = Range(m.range(at: 1), in: html) else { continue }
            let raw = html[r].replacingOccurrences(of: "&amp;", with: "&").trimmingCharacters(in: .whitespaces)
            guard let u = URL(string: raw, relativeTo: base)?.absoluteURL, u.scheme?.hasPrefix("http") == true else { continue }
            return u.scheme == "http" ? URL(string: "https" + u.absoluteString.dropFirst(4)) : u
        }
        return nil
    }
}
