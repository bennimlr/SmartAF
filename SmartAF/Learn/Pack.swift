import Foundation

/// Ein Lernpaket zum Einfügen: ein eigenes Thema mit Lernpfad, Quellen und passenden News-Feeds.
/// Format siehe docs/lernpaket.md. Inhalte sind nur Links zu seriösen Quellen, keine geschriebenen Texte.
struct Pack: Codable, Identifiable, Hashable {
    struct Step: Codable, Hashable {
        let title: String
        let resources: [PackResource]
    }

    struct PackResource: Codable, Hashable {
        let title: String
        let source: String
        let kind: ResourceKind
        let url: URL
        let lang: String?
        let feed: URL?
    }

    struct PackFeed: Codable, Hashable {
        let name: String
        let url: URL
        let language: String?
    }

    let format: String
    let version: Int
    let id: String
    let title: String
    let symbol: String?
    let color: String?
    let steps: [Step]
    let more: [PackResource]?
    let feeds: [PackFeed]?

    var allResources: [PackResource] { steps.flatMap(\.resources) + (more ?? []) }

    func resource(_ r: PackResource, index: Int) -> Resource {
        Resource(id: "\(id)-\(index)", title: r.title, source: r.source, kind: r.kind, url: r.url, lang: r.lang ?? "de", tags: [], feed: r.feed, free: true)
    }

    /// Als Feed für die News (eigenes Medium „Paket“, Thema bleibt erhalten)
    var newsFeeds: [Feed] {
        (feeds ?? []).enumerated().map { i, f in
            Feed(id: "pack-\(id)-\(i)", name: f.name, outlet: Pack.outletID(for: f.url), url: f.url, topic: .wirtschaft, language: f.language ?? "de", scope: nil, paid: nil)
        }
    }

    /// Bekanntes Medium anhand der Domain, sonst „pack“
    static func outletID(for url: URL) -> String {
        let host = url.host()?.lowercased() ?? ""
        let known: [(String, String)] = [("tagesschau", "tagesschau"), ("ft.com", "ft"), ("theguardian", "guardian"), ("cnbc", "cnbc"),
                                         ("handelsblatt", "handelsblatt"), ("derstandard", "derstandard"), ("diepresse", "diepresse"),
                                         ("nytimes", "nyt"), ("economist", "economist"), ("bbc", "bbc"), ("orf.at", "orf"), ("spiegel", "spiegel"),
                                         ("zeit.de", "zeit"), ("faz.net", "faz"), ("welt.de", "welt"), ("ecb.europa", "ezb"), ("dowjones", "wsj"), ("npr", "npr")]
        return known.first { host.contains($0.0) }?.1 ?? "pack"
    }

    // MARK: Prüfen

    enum ParseError: LocalizedError {
        case notJSON(String), wrongFormat, empty, insecure(String)
        var errorDescription: String? {
            switch self {
            case .notJSON(let m): "Das ist kein gültiges Paket (JSON-Fehler: \(m))."
            case .wrongFormat: "Das ist kein SmartAF-Lernpaket (\"format\": \"smartaf-paket\" fehlt)."
            case .empty: "Das Paket enthält keine Quellen."
            case .insecure(let u): "Unsichere Adresse (nur https erlaubt): \(u)"
            }
        }
    }

    /// Liest eingefügten Text. Erlaubt Code-Blöcke (```json … ```) drumherum.
    static func parse(_ text: String) throws -> Pack {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = t.firstIndex(of: "{"), let end = t.lastIndex(of: "}") { t = String(t[start...end]) }
        let pack: Pack
        do { pack = try JSONDecoder().decode(Pack.self, from: Data(t.utf8)) } catch let e as DecodingError {
            throw ParseError.notJSON(describe(e))
        }
        guard pack.format == "smartaf-paket" else { throw ParseError.wrongFormat }
        guard !pack.allResources.isEmpty else { throw ParseError.empty }
        for u in pack.allResources.flatMap({ [$0.url] + ($0.feed.map { [$0] } ?? []) }) + (pack.feeds ?? []).map(\.url) where u.scheme != "https" {
            throw ParseError.insecure(u.absoluteString)
        }
        return pack
    }

    /// Hinweise, die das Einfügen nicht verhindern
    var warnings: [String] {
        var w: [String] = []
        let wiki = allResources.filter { $0.url.host()?.contains("wikipedia") == true }
        if !wiki.isEmpty { w.append("\(wiki.count) Quelle(n) von Wikipedia. Besser Britannica, bpb oder Unis.") }
        let ids = Set(LearningCatalog.shared.categories.map(\.id))
        if ids.contains(id) { w.append("Die ID „\(id)“ ist schon eine feste Kategorie.") }
        return w
    }

    private static func describe(_ e: DecodingError) -> String {
        switch e {
        case .keyNotFound(let k, _): "Feld „\(k.stringValue)“ fehlt"
        case .typeMismatch(_, let c), .valueNotFound(_, let c): "falscher Wert bei „\(c.codingPath.map(\.stringValue).joined(separator: "."))“"
        case .dataCorrupted(let c): c.codingPath.isEmpty ? "Text ist kein JSON" : "ungültig bei „\(c.codingPath.map(\.stringValue).joined(separator: "."))“"
        @unknown default: "unbekannt"
        }
    }
}


/// Prompt, mit dem Claude ein Lernpaket schreibt (data/paket-prompt.txt). Die App erzeugt selbst keinen Inhalt.
enum PackPrompt {
    static let template: String = {
        guard let u = Bundle.main.url(forResource: "paket-prompt", withExtension: "txt", subdirectory: "data") else { return "" }
        return (try? String(contentsOf: u, encoding: .utf8)) ?? ""
    }()

    static func text(topic: String, template: String = template) -> String {
        template.replacingOccurrences(of: "<THEMA>", with: topic.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
