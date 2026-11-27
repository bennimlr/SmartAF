import Foundation

/// A chapter mark from a video / episode description ("12:34 The fall of Rome")
public struct Chapter: Codable, Hashable, Sendable {
    public var seconds: Int
    public var title: String
    public init(seconds: Int, title: String) { self.seconds = seconds; self.title = title }
}

/// Turns a YouTube / podcast description into a short preview of the creator's own words: sponsor reads,
/// links, social handles, hashtags, chapter lists and credits are removed. If nothing prose-like is left,
/// there is no preview at all.
public enum DescriptionCleaner {
    public struct Result: Equatable, Sendable {
        public var preview: String
        public var chapters: [Chapter]
    }

    public static let previewLength = 300

    public static func clean(_ raw: String) -> Result {
        var chapters: [Chapter] = []
        var paragraphs: [String] = []
        var current: [String] = []
        // a paragraph with a promo line or link in it is an ad block as a whole ("Ready to be seen? …:" + link)
        var tainted = false
        func flush() {
            if !current.isEmpty && !tainted { paragraphs.append(current.joined(separator: " ")) }
            current = []; tainted = false
        }

        for rawLine in lines(of: raw) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { flush(); continue }
            if isCreditsHeader(line) { break }
            if let c = chapter(line) { chapters.append(c); flush(); continue }
            if isNoise(line) { tainted = true; continue }
            current.append(line)
        }
        flush()

        let preview = paragraphs.first { isProse($0) }.map { cut($0, to: previewLength) } ?? ""
        return Result(preview: preview, chapters: chapters)
    }

    public static func preview(_ raw: String) -> String { clean(raw).preview }

    // MARK: parts

    /// Lines with HTML line breaks and tags handled, entities decoded
    static func lines(of raw: String) -> [String] {
        var s = raw.replacingOccurrences(of: "<br\\s*/?>|</p>|</li>|</div>", with: "\n", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        return s.components(separatedBy: .newlines).map { FeedParser.plainText($0) }
    }

    static let creditHeaders: Set<String> = ["sources", "source", "quellen", "quelle", "music", "musik", "credits", "references",
                                             "literatur", "links", "weiterführende links", "further reading", "sources and further reading",
                                             "quellen und links", "mitwirkende", "team", "music by", "musik von"]

    static let creditStarts = ["special thanks", "thanks to", "thank you to", "huge thanks", "big thanks", "a huge thank", "a big thank",
                               "a massive thank", "many thanks", "written by", "edited by", "animation by", "animated by", "produced by",
                               "directed by", "narrated by", "illustrated by", "research by", "in additional research", "upper class",
                               "middle class", "lower class", "patreon", "supporters", "danke an", "vielen dank an", "ein großes dankeschön",
                               "redaktion:", "autor:", "autorin:", "schnitt:", "sprecher:", "sprecherin:", "kamera:", "grafik:"]

    static func isCreditsHeader(_ line: String) -> Bool {
        let l = line.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " :-–—*#📚🎵🎶"))
        if creditHeaders.contains(l) { return true }
        // "Sources:" / "Quellen: https://…" / "Music: Epidemic Sound"
        if creditHeaders.contains(where: { line.lowercased().hasPrefix($0 + ":") }) { return true }
        // thank-you lists, supporter tiers and production credits start the end block of a description
        return creditStarts.contains { l.hasPrefix($0) }
    }

    static func chapter(_ line: String) -> Chapter? {
        let pattern = "^[\\[(]?((\\d{1,2}):)?(\\d{1,2}):(\\d{2})[\\])]?\\s*[-–—|:]?\\s*(.+)$"
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) else { return nil }
        func group(_ i: Int) -> String? { Range(m.range(at: i), in: line).map { String(line[$0]) } }
        let h = Int(group(2) ?? "0") ?? 0, min = Int(group(3) ?? "0") ?? 0, sec = Int(group(4) ?? "0") ?? 0
        guard let title = group(5)?.trimmingCharacters(in: .whitespaces), !title.isEmpty else { return nil }
        return Chapter(seconds: h * 3600 + min * 60 + sec, title: title)
    }

    /// Promo signals (German and English), matched case-insensitively, mostly on word boundaries
    static let promoPatterns: [String] = [
        "https?://", "\\bwww\\.", "\\b[a-z0-9-]+\\.(com|de|at|ch|io|ly|co|net|org|tv|me|gg|link)/",
        "\\bbit\\.ly\\b", "\\bamzn\\b", "\\bamazon\\.",
        "\\b(use|with|mit dem|using|promo|rabatt|gutschein|discount)[- ]?code", "\\bcode\\s*:?\\s*[a-z]*\\d+[a-z0-9]*\\b",
        "\\bpromo", "\\brabatt", "% off", "%\\s+(rabatt|günstiger|off)", "\\bdiscount", "\\bsponsor", "\\bgesponsert",
        "\\bwerbung\\b", "\\banzeige\\b", "\\baffiliate", "\\blink in\\b", "\\blinks? (below|unten)\\b", "\\bnewsletter",
        "\\bpatreon", "\\bmerch", "\\bshop\\b", "\\bonline-?shop", "\\buse code\\b", "\\bmit dem code\\b",
        "\\bcheck out\\b", "\\bsign up\\b", "\\bsubscribe\\b", "\\babonnier", "\\bkanal abonnieren", "\\btry\\b.*\\bfree\\b",
        "\\bkostenlos testen\\b", "\\bgratis testen\\b", "\\bfree trial\\b", "\\bmembership\\b", "\\bmitglied werden\\b",
        "\\binstagram\\b", "\\btiktok\\b", "\\btwitter\\b", "\\bx\\.com\\b", "\\bdiscord\\b", "\\bfacebook\\b",
        "\\bbluesky\\b", "\\bsupport (us|the channel)\\b", "\\bunterstütz", "\\bpaypal\\b", "\\bspende", "\\bdonate\\b",
        "\\bexclusive q&as?\\b", "\\bsee new videos early\\b", "\\bearly access\\b", "\\bdisclaimer\\b", "\\bon behalf of\\b",
        "\\bfunded by\\b", "\\bin partnership with\\b", "\\bin zusammenarbeit mit\\b", "\\bkickstarter\\b", "\\bpre-?orders?\\b",
        "\\bbacked us\\b", "\\bour (upcoming|new) [a-z ]{0,20}(game|book|calendar|course|poster|product)", "\\bis out now\\b",
        "\\bin return for\\b", "\\bkeep creating free\\b", ":\\s*[✅👉⬇️👇➡️]*\\s*$",
        "\\bnot (an )?official\\b", "\\bnot approved by\\b", "\\bnot affiliated\\b", "\\bfor helping us\\b",
        "\\bfollow us\\b", "\\bfolgt uns\\b", "^@\\w+", "\\s@\\w+",
    ]
    static let promoRegex: NSRegularExpression = {
        try! NSRegularExpression(pattern: promoPatterns.joined(separator: "|"), options: [.caseInsensitive])
    }()

    static func isNoise(_ line: String) -> Bool {
        if promoRegex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil { return true }
        // mostly hashtags / emoji / symbols
        let words = line.split(separator: " ")
        if !words.isEmpty, Double(words.filter { $0.hasPrefix("#") }.count) / Double(words.count) >= 0.5 { return true }
        let letters = line.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count
        return Double(letters) / Double(max(1, line.unicodeScalars.count)) < 0.5
    }

    static func isProse(_ p: String) -> Bool {
        guard p.count >= 60 else { return false }
        let words = p.split(separator: " ")
        let letters = p.unicodeScalars.filter { CharacterSet.letters.contains($0) || $0 == " " }.count
        return words.count >= 8 && Double(letters) / Double(p.unicodeScalars.count) > 0.8
    }

    static func cut(_ s: String, to n: Int) -> String {
        guard s.count > n else { return s }
        let head = String(s.prefix(n))
        // end at the last sentence end if it is not too early, else at the last word
        if let r = head.range(of: "[.!?](\\s|$)", options: [.regularExpression, .backwards]),
           head.distance(from: head.startIndex, to: r.lowerBound) > n / 2 {
            return String(head[..<r.upperBound]).trimmingCharacters(in: .whitespaces)
        }
        if let sp = head.lastIndex(of: " ") { return String(head[..<sp]) + " …" }
        return head + " …"
    }
}
