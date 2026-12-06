import Foundation

/// Eine Zeile Untertitel/Transkript mit Startzeit in Sekunden.
struct TranscriptLine: Codable, Hashable, Identifiable {
    var start: Double
    var text: String
    var id: String { "\(start)-\(text.prefix(24))" }
}

enum Transcript {
    /// YouTube „json3“: {"events":[{"tStartMs":0,"segs":[{"utf8":"Hallo"}]}]}
    static func parseJSON3(_ data: Data) -> [TranscriptLine] {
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

    /// Timed-Text-XML (`<text start="1.2">…</text>` oder srv3 `<p t="1200">…</p>`)
    static func parseXML(_ xml: String) -> [TranscriptLine] {
        var lines: [TranscriptLine] = []
        let patterns = [("<text[^>]*start=\"([0-9.]+)\"[^>]*>(.*?)</text>", 1.0), ("<p[^>]*\\st=\"([0-9]+)\"[^>]*>(.*?)</p>", 1000.0)]
        for (pattern, divisor) in patterns {
            guard let re = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else { continue }
            for m in re.matches(in: xml, range: NSRange(xml.startIndex..., in: xml)) {
                guard let s = Range(m.range(at: 1), in: xml), let t = Range(m.range(at: 2), in: xml), let start = Double(xml[s]) else { continue }
                let text = Plain.plain(String(xml[t]), limit: 10_000)
                if !text.isEmpty { lines.append(TranscriptLine(start: start / divisor, text: text)) }
            }
            if !lines.isEmpty { break }
        }
        return merged(lines)
    }

    /// WebVTT und SRT (Podcasting-2.0-Transkripte)
    static func parseCues(_ text: String) -> [TranscriptLine] {
        var lines: [TranscriptLine] = []
        let blocks = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n\n")
        for b in blocks {
            let rows = b.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
            guard let i = rows.firstIndex(where: { $0.contains("-->") }) else { continue }
            let startText = rows[i].components(separatedBy: "-->")[0].trimmingCharacters(in: .whitespaces)
            guard let start = seconds(startText) else { continue }
            let body = rows[(i + 1)...].joined(separator: " ")
            let clean = Plain.plain(body.replacingOccurrences(of: #"<v [^>]*>"#, with: "", options: .regularExpression), limit: 10_000)
            if !clean.isEmpty { lines.append(TranscriptLine(start: start, text: clean)) }
        }
        return merged(lines)
    }

    /// Podcasting-2.0-JSON: {"segments":[{"startTime":0.5,"body":"…"}]}
    static func parsePodcastJSON(_ data: Data) -> [TranscriptLine] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let segs = json["segments"] as? [[String: Any]] else { return [] }
        return merged(segs.compactMap { s in
            guard let t = (s["startTime"] as? NSNumber)?.doubleValue, let b = s["body"] as? String, !b.isEmpty else { return nil }
            return TranscriptLine(start: t, text: b)
        })
    }

    static func parse(_ data: Data) -> [TranscriptLine] {
        for parsed in [parseJSON3(data), parsePodcastJSON(data)] where !parsed.isEmpty { return parsed }
        let text = String(data: data, encoding: .utf8) ?? ""
        if text.contains("-->") { return parseCues(text) }
        return parseXML(text)
    }

    /// „01:02:03.500“ / „02:03,5“ → Sekunden
    static func seconds(_ s: String) -> Double? {
        let parts = s.replacingOccurrences(of: ",", with: ".").split(separator: ":").map { Double($0) }
        guard !parts.isEmpty, parts.allSatisfy({ $0 != nil }) else { return nil }
        return parts.compactMap { $0 }.reduce(0) { $0 * 60 + $1 }
    }

    /// Automatische Untertitel kommen in kleinen Stücken; zu Sätzen zusammenfügen (höchstens ~20 s)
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

    static func search(_ lines: [TranscriptLine], _ query: String) -> [TranscriptLine] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return lines }
        return lines.filter { $0.text.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    /// Index der Zeile, die bei `time` läuft
    static func current(_ lines: [TranscriptLine], at time: Double) -> Int? {
        lines.lastIndex { $0.start <= time + 0.25 }
    }

    /// „1:02:03“ / „4:05“
    static func clock(_ seconds: Double) -> String {
        let t = max(0, Int(seconds.isFinite ? seconds : 0))
        return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t / 60 % 60, t % 60) : String(format: "%d:%02d", t / 60, t % 60)
    }

    static func youtubeID(_ link: String) -> String? {
        guard let c = URLComponents(string: link), let host = c.host?.lowercased(),
              host.contains("youtube.com") || host.contains("youtu.be") || host.contains("youtube-nocookie.com") else { return nil }
        if let v = c.queryItems?.first(where: { $0.name == "v" })?.value { return v }
        let parts = c.path.split(separator: "/")
        if host.contains("youtu.be") { return parts.first.map(String.init) }
        if let i = parts.firstIndex(where: { $0 == "shorts" || $0 == "embed" || $0 == "live" }), i + 1 < parts.count { return String(parts[i + 1]) }
        return nil
    }
}
