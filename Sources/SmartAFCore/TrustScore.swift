import Foundation

/// One outlet from the curated list in data/outlets.json (shared with the Android app).
/// Every value carries where it comes from; nothing is estimated by AI.
public struct Outlet: Codable, Hashable, Sendable {
    public struct Survey: Codable, Hashable, Sendable {
        /// Percent of people who know the brand and trust / are neutral / distrust it
        public var trust: Int, neither: Int, distrust: Int
        public var brand: String
        public var basis: String
    }
    public struct Reprimands: Codable, Hashable, Sendable {
        /// Upheld press-council violations in that year
        public var count: Int
        /// Complaints handled (with or without a violation)
        public var cases: Int?
        public var year: Int
        public var basis: String
    }
    public struct Leaning: Codable, Hashable, Sendable {
        /// −1 = left … 0 = centre … +1 = right
        public var value: Double
        /// The rating as the source names it ("Lean Left")
        public var label: String
        public var basis: String
    }

    public var id: String
    public var name: String
    /// Lower-case outlet names as `ContrastRanking.outlet` returns them; prefix matches count
    public var match: [String]
    public var country: String
    /// public, quality, regional, tabloid, magazine, private-tv, portal, agency, science, creator, official, reference
    public var type: String
    /// false: no political reporting, so no left/right scale
    public var political: Bool
    public var survey: Survey?
    public var reprimands: Reprimands?
    public var leaning: Leaning?
}

public struct OutletBasis: Codable, Hashable, Sendable {
    public var label: String
    public var url: String
}

public struct OutletCatalog: Codable, Sendable {
    public var version: Int
    public var updated: String
    public var basis: [String: OutletBasis]
    public var outlets: [Outlet]

    /// The list that ships with the app (generated from data/outlets.json by scripts/gen-outlets.py)
    public static let shared: OutletCatalog = {
        (try? JSONDecoder().decode(OutletCatalog.self, from: Data(OutletData.json.utf8)))
            ?? OutletCatalog(version: 0, updated: "", basis: [:], outlets: [])
    }()

    /// Outlet for a source name ("tagesschau – Ausland", "Der Standard – Wissenschaft", "ORF News")
    public func outlet(for source: String) -> Outlet? {
        let key = ContrastRanking.outlet(source)
        let full = source.lowercased()
        var best: (Outlet, Int)?
        for o in outlets {
            for m in o.match where key == m || key.hasPrefix(m + " ") || key.hasPrefix(m) && m.count >= 4 || full.hasPrefix(m) && m.count >= 4 {
                if m.count > (best?.1 ?? 0) { best = (o, m.count) }
            }
        }
        return best?.0
    }
}

/// What kind of piece an item is, read from its title, link and teaser (plain text rules, no AI)
public enum PieceKind: String, Sendable {
    case report, opinion, agency

    static let opinionTitle = ["kommentar:", "kommentar –", "meinung:", "kolumne:", "leitartikel:", "gastkommentar", "gastbeitrag",
                               "opinion:", "opinion |", "editorial:", "op-ed", "essay:", "pro & contra", "pro und contra"]
    static let opinionPath = ["/meinung", "/kommentar", "/kommentare", "/kolumne", "/leitartikel", "/debatte/", "/opinion",
                              "/commentisfree", "/leaders/", "/editorials", "/gastkommentar", "/standpunkt"]
    static let agencyMarks = ["(dpa)", "dpa/", "(apa)", "apa/", "(afp)", "afp/", "(reuters)", "(ap)", "(kna)", "(epd)", "(sda)"]

    public static func of(title: String, link: String, summary: String) -> PieceKind {
        let t = title.lowercased(), l = link.lowercased(), s = summary.lowercased()
        if opinionTitle.contains(where: { t.hasPrefix($0) || t.contains(" " + $0) }) || opinionPath.contains(where: l.contains) { return .opinion }
        if agencyMarks.contains(where: { s.hasPrefix($0) || s.contains(" " + $0) || s.contains("–" + $0) }) { return .agency }
        return .report
    }
}

/// Does a text link to a primary source (study, authority, original document)?
public enum PrimarySource {
    static let hosts = ["doi.org", "arxiv.org", "nature.com", "science.org", "thelancet.com", "nejm.org", "pubmed", "ncbi.nlm.nih.gov",
                        "bmj.com", "plos.org", "sciencedirect.com", "springer.com", "who.int", "un.org", "oecd.org", "europa.eu",
                        "destatis.de", "statistik.at", "bundestag.de", "parlament.gv.at", "ris.bka.gv.at", "ots.at", "bverfg.de",
                        "curia.europa.eu", "imf.org", "worldbank.org", "ourworldindata.org"]

    /// All absolute link targets in an HTML fragment
    public static func hrefs(inHTML html: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: "href=\"(https?:[^\"]+)\"") else { return [] }
        let ns = html as NSString
        return re.matches(in: html, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range(at: 1)) }
    }

    /// Links that point to studies, authorities or official documents (government domains included)
    public static func links(in urls: [String]) -> [String] {
        urls.filter { u in
            guard let host = URL(string: u)?.host?.lowercased() else { return false }
            return hosts.contains { host == $0 || host.hasSuffix("." + $0) || u.lowercased().contains($0 + "/") }
                || host.hasSuffix(".gov") || host.hasSuffix(".gv.at") || host.hasSuffix(".bund.de") || host.hasSuffix(".admin.ch")
                || u.lowercased().hasSuffix(".pdf")
        }
    }
}

/// Trust score 1…5 (shown as dots) and the left/right leaning of an outlet, with the reasons for both.
public enum TrustScore {
    public struct Reason: Hashable, Sendable {
        public var text: String
        /// effect on the score in points, 0 = only information
        public var delta: Double
        public var basis: OutletBasis?
    }

    public struct Result: Sendable {
        public var score: Double
        public var reasons: [Reason]
        /// No survey or press-council data for this outlet: the score rests on the item signals and your ratings
        public var thinData: Bool
        public var outlet: Outlet?
        public var kind: PieceKind
        public var dots: Int { max(1, min(5, Int(score.rounded()))) }
        /// Marked (never hidden) when this low
        public var isLow: Bool { score < 2.5 }
        public var label: String { Signal.label(score) }
    }

    public struct Input: Sendable {
        public var source: String
        public var title: String
        public var link: String
        public var summary: String
        public var topicId: String?
        /// Distinct outlets reporting the same story (incl. this one); nil = not a news story / unknown
        public var outletsReporting: Int?
        /// Primary-source links found in the full text; nil = text not loaded
        public var primaryLinks: [String]?
        /// Your star average for this source and how many items you rated
        public var myAverage: Double?
        public var myCount: Int
        public init(source: String, title: String, link: String, summary: String = "", topicId: String? = nil,
                    outletsReporting: Int? = nil, primaryLinks: [String]? = nil, myAverage: Double? = nil, myCount: Int = 0) {
            self.source = source; self.title = title; self.link = link; self.summary = summary; self.topicId = topicId
            self.outletsReporting = outletsReporting; self.primaryLinks = primaryLinks; self.myAverage = myAverage; self.myCount = myCount
        }
    }

    /// Outlet base 1…5 from the survey (share of trust among those with an opinion) and press-council violations
    public static func base(_ o: Outlet, catalog: OutletCatalog = .shared) -> (value: Double, reasons: [Reason])? {
        var reasons: [Reason] = []
        var value: Double?
        if let s = o.survey {
            let share = Double(s.trust) / Double(max(1, s.trust + s.distrust))
            value = 1 + 4 * share
            reasons.append(Reason(text: "\(s.trust) % vertrauen \(s.brand), \(s.distrust) % nicht (Umfrage)", delta: 0, basis: catalog.basis[s.basis]))
        }
        if let r = o.reprimands {
            let minus = min(1.0, Double(r.count) * 0.15)
            value = (value ?? 3) - minus
            let text = r.count == 0
                ? "Presserat \(r.year): kein Verstoß" + (r.cases.map { " bei \($0) Beschwerden" } ?? "")
                : "Presserat \(r.year): \(r.count) \(r.count == 1 ? "Verstoß" : "Verstöße") gegen den Ehrenkodex"
            reasons.append(Reason(text: text, delta: -minus, basis: catalog.basis[r.basis]))
        }
        return value.map { ($0, reasons) }
    }

    public static func compute(_ input: Input, catalog: OutletCatalog = .shared) -> Result {
        let outlet = catalog.outlet(for: input.source)
        var reasons: [Reason] = []
        var score = 3.0
        var thin = true
        if let o = outlet, let b = base(o, catalog: catalog) {
            score = b.value
            reasons += b.reasons
            thin = false
        } else {
            reasons.append(Reason(text: "Für diese Quelle gibt es noch keine Umfrage oder Presserat-Daten", delta: 0, basis: nil))
        }

        let kind = PieceKind.of(title: input.title, link: input.link, summary: input.summary)
        switch kind {
        case .opinion: score -= 0.3; reasons.append(Reason(text: "Meinungsbeitrag: Einschätzung, kein Bericht", delta: -0.3, basis: nil))
        case .agency: score += 0.2; reasons.append(Reason(text: "Agenturmeldung: geprüfte Nachrichtenagentur", delta: 0.2, basis: nil))
        case .report: break
        }

        if let n = input.outletsReporting {
            if n >= 3 { score += 0.4; reasons.append(Reason(text: "\(n) unabhängige Medien berichten dasselbe", delta: 0.4, basis: nil)) }
            else if n == 2 { score += 0.2; reasons.append(Reason(text: "Ein weiteres Medium berichtet dasselbe", delta: 0.2, basis: nil)) }
            else { score -= 0.2; reasons.append(Reason(text: "Bisher berichtet nur diese Quelle", delta: -0.2, basis: nil)) }
        }

        if let links = input.primaryLinks, !links.isEmpty {
            score += 0.3
            let host = URL(string: links[0])?.host?.replacingOccurrences(of: "www.", with: "") ?? ""
            reasons.append(Reason(text: "Verlinkt eine Primärquelle (\(host)\(links.count > 1 ? " und \(links.count - 1) weitere" : ""))", delta: 0.3, basis: nil))
        }

        if let mine = input.myAverage, input.myCount > 0 {
            let w = min(0.5, Double(input.myCount) / Double(input.myCount + 4))
            let before = score
            score = score * (1 - w) + mine * w
            reasons.append(Reason(text: "Deine Bewertung: Ø \(Signal.label(mine)) aus \(input.myCount)", delta: score - before, basis: nil))
            if input.myCount >= 3 { thin = false }
        }

        return Result(score: max(1, min(5, score)), reasons: reasons, thinData: thin, outlet: outlet, kind: kind)
    }

    // MARK: leaning

    public enum LeaningState: Equatable, Sendable {
        /// −1 … +1 with the rating's name and where it comes from
        case rated(value: Double, label: String, basis: OutletBasis?)
        /// political outlet, but no rating from an outside source yet
        case unrated
        /// no political reporting (science, explainers, reference)
        case unpolitical
    }

    static let politicalTopics: Set<String> = ["news", "society"]

    public static func leaning(source: String, topicId: String?, catalog: OutletCatalog = .shared) -> LeaningState {
        if let o = catalog.outlet(for: source) {
            if !o.political { return .unpolitical }
            if let l = o.leaning { return .rated(value: max(-1, min(1, l.value)), label: germanLabel(l.value), basis: catalog.basis[l.basis]) }
            return .unrated
        }
        if let t = topicId, !politicalTopics.contains(t) { return .unpolitical }
        return .unrated
    }

    /// Five steps, German
    public static func germanLabel(_ v: Double) -> String {
        switch v {
        case ..<(-0.5): "links"
        case ..<(-0.17): "mitte-links"
        case ...0.17: "Mitte"
        case ...0.5: "mitte-rechts"
        default: "rechts"
        }
    }
}
