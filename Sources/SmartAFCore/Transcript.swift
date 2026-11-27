import Foundation

/// One caption line of a video, with its start time
public struct TranscriptLine: Codable, Hashable, Identifiable, Sendable {
    public var start: Double
    public var text: String
    public var id: String { "\(start)-\(text.prefix(20))" }
    public init(start: Double, text: String) { self.start = start; self.text = text }
}

public enum Transcript {
    /// YouTube's caption format "json3": {"events":[{"tStartMs":0,"segs":[{"utf8":"Hello"}]}]}
    public static func parseJSON3(_ data: Data) -> [TranscriptLine] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let events = json["events"] as? [[String: Any]] else { return [] }
        let lines = events.compactMap { e -> TranscriptLine? in
            guard let start = (e["tStartMs"] as? NSNumber)?.doubleValue, let segs = e["segs"] as? [[String: Any]] else { return nil }
            let text = segs.compactMap { $0["utf8"] as? String }.joined()
                .replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
            return text.isEmpty ? nil : TranscriptLine(start: start / 1000, text: text)
        }
        return merged(lines)
    }

    /// Timed-text XML (`<text start="1.2" dur="3">…</text>` or srv3 `<p t="1200">…</p>`)
    public static func parseXML(_ xml: String) -> [TranscriptLine] {
        var lines: [TranscriptLine] = []
        let patterns = [("<text[^>]*start=\"([0-9.]+)\"[^>]*>(.*?)</text>", 1.0), ("<p[^>]*\\st=\"([0-9]+)\"[^>]*>(.*?)</p>", 1000.0)]
        for (pattern, divisor) in patterns {
            guard let re = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else { continue }
            for m in re.matches(in: xml, range: NSRange(xml.startIndex..., in: xml)) {
                guard let s = Range(m.range(at: 1), in: xml), let t = Range(m.range(at: 2), in: xml), let start = Double(xml[s]) else { continue }
                let text = FeedParser.plainText(String(xml[t]))
                if !text.isEmpty { lines.append(TranscriptLine(start: start / divisor, text: text)) }
            }
            if !lines.isEmpty { break }
        }
        return merged(lines)
    }

    public static func parse(_ data: Data) -> [TranscriptLine] {
        let json = parseJSON3(data)
        if !json.isEmpty { return json }
        return parseXML(String(data: data, encoding: .utf8) ?? "")
    }

    /// Auto captions come in tiny pieces; join them into lines of about a sentence (but at most ~20 s)
    static func merged(_ lines: [TranscriptLine]) -> [TranscriptLine] {
        var out: [TranscriptLine] = []
        for l in lines.sorted(by: { $0.start < $1.start }) {
            if var last = out.last, last.text.count < 90, l.start - last.start < 20,
               !(last.text.hasSuffix(".") || last.text.hasSuffix("?") || last.text.hasSuffix("!")) {
                last.text += " " + l.text
                out[out.count - 1] = last
            } else {
                out.append(l)
            }
        }
        return out
    }

    public static func search(_ lines: [TranscriptLine], _ query: String) -> [TranscriptLine] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return lines }
        return lines.filter { $0.text.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    /// Index of the line playing at `time`
    public static func current(_ lines: [TranscriptLine], at time: Double) -> Int? {
        lines.lastIndex { $0.start <= time + 0.25 }
    }

    /// "1:02:03" / "4:05"
    public static func clock(_ seconds: Double) -> String {
        let t = max(0, Int(seconds))
        return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t / 60 % 60, t % 60) : String(format: "%d:%02d", t / 60, t % 60)
    }

    /// Video id from a YouTube link
    public static func youtubeID(_ link: String) -> String? {
        guard let c = URLComponents(string: link) else { return nil }
        if let v = c.queryItems?.first(where: { $0.name == "v" })?.value { return v }
        let parts = c.path.split(separator: "/")
        if c.host?.contains("youtu.be") == true { return parts.first.map(String.init) }
        if let i = parts.firstIndex(where: { $0 == "shorts" || $0 == "embed" || $0 == "live" }), i + 1 < parts.count { return String(parts[i + 1]) }
        return nil
    }
}

/// Podcasting 2.0 chapters (`<podcast:chapters url=… type="application/json+chapters">`)
public enum PodcastChapters {
    public static func parse(_ data: Data) -> [Chapter] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["chapters"] as? [[String: Any]] else { return [] }
        return list.compactMap { c in
            guard let t = (c["startTime"] as? NSNumber)?.doubleValue, let title = c["title"] as? String, !title.isEmpty else { return nil }
            if (c["toc"] as? Bool) == false { return nil }
            return Chapter(seconds: Int(t), title: title)
        }
    }
}

/// "Ablenkungen ausblenden": CSS selectors of elements you hid, per website (host without "www.")
public enum HiddenElements {
    public static let maxPerSite = 100
    public static let maxSelectorLength = 400

    public static func site(_ host: String?) -> String {
        var h = (host ?? "").lowercased()
        if h.hasPrefix("www.") { h.removeFirst(4) }
        return h
    }

    public static func adding(_ selector: String, site: String, to map: [String: [String]]) -> [String: [String]] {
        let sel = selector.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !site.isEmpty, !sel.isEmpty, sel.count <= maxSelectorLength, !sel.contains("{"), !sel.contains("}") else { return map }
        var m = map
        var list = (m[site] ?? []).filter { $0 != sel }
        list.append(sel)
        if list.count > maxPerSite { list.removeFirst(list.count - maxPerSite) }
        m[site] = list
        return m
    }

    public static func removing(_ selector: String?, site: String, from map: [String: [String]]) -> [String: [String]] {
        var m = map
        if let selector { m[site] = (m[site] ?? []).filter { $0 != selector } } else { m[site] = nil }
        if m[site]?.isEmpty == true { m[site] = nil }
        return m
    }

    /// The stylesheet that hides them (each rule on its own, so one broken selector cannot disable the others)
    public static func css(_ selectors: [String]) -> String {
        selectors.filter { !$0.contains("{") && !$0.contains("}") }
            .map { "\($0) { display: none !important; }" }.joined(separator: "\n")
    }
}
