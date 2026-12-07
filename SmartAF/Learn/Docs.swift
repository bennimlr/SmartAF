import SwiftUI
import Observation

/// Dokus aus den Mediatheken (ORF, ARD, ZDF, arte, 3sat, phoenix) zu einer Meldung oder einem Lernpaket.
/// Gesucht wird über MediathekViewWeb, einen Suchindex der öffentlich-rechtlichen Mediatheken; abgespielt wird
/// auf der Seite des Senders. Nur längere Sendungen, keine Nachrichtensendungen.
enum Docs {
    struct Doc: Identifiable, Hashable {
        let title: String
        let topic: String
        let channel: String
        let summary: String
        let published: Date
        let minutes: Int
        let page: URL
        var id: String { page.absoluteString }
    }

    /// Sender mit Dokus auf Deutsch (Kanalnamen wie bei MediathekViewWeb)
    static let channels = ["ard", "zdf", "orf", "arte.de", "3sat", "phoenix", "zdfinfo", "br", "swr", "wdr", "ndr", "mdr", "hr", "srf"]

    /// Nachrichten- und Magazinformate, die keine Doku sind
    static let excludedWords = ["journal", "tagesschau", "tagesthemen", "heute", "zib", "nachrichten", "pressekonferenz",
                                "live", "gebärdensprache", "hörfassung", "audiodeskription", "trailer", "vorschau",
                                // Sportübertragungen (z. B. „Fußball: Nations League … Highlights“)
                                "sport", "sportschau", "sportstudio", "fußball", "highlights", "spieltag", "league", "bundesliga",
                                "länderspiel", "ski", "skispringen", "biathlon", "tennis", "eishockey", "handball", "formel 1", "olympia"]

    static func feedURL(term: String, minMinutes: Int = 25) -> URL? {
        let q = channels.map { "!" + $0 }.joined(separator: " ") + " " + term + " >\(minMinutes)"
        var c = URLComponents(string: "https://mediathekviewweb.de/feed")
        c?.queryItems = [URLQueryItem(name: "query", value: q)]
        return c?.url
    }

    /// Suchbegriff: ein Land oder ein seltenes Wort aus dem Titel, sonst der erste erkannte Begriff
    static func term(title: String, countries: [String]) -> String? {
        if let c = countries.first.flatMap({ Geo.byID[$0] }) { return c.name }
        if let w = Listening.distinctive(title, limit: 1).first { return w.label }
        return Background.concepts(in: title).first?.triggers.first?.trimmingCharacters(in: .whitespaces)
    }

    static func isDoc(_ d: Doc, minMinutes: Int = 25) -> Bool {
        guard d.minutes >= minMinutes else { return false }
        let t = (d.title + " " + d.topic).lowercased()
        return !excludedWords.contains { w in t.range(of: "\\b" + w + "\\b", options: .regularExpression) != nil }
    }

    /// Doppelte Sendungen (gleicher Titel auf mehreren Sendern) nur einmal, neueste zuerst
    static func pick(_ docs: [Doc], limit: Int = 3) -> [Doc] {
        var seen = Set<String>()
        return docs.filter { isDoc($0) }
            .sorted { $0.published > $1.published }
            .filter { seen.insert($0.title.lowercased()).inserted }
            .prefix(limit).map { $0 }
    }

    // MARK: Feed lesen (MediathekViewWeb liefert Sender in dc:creator, Dauer in duration, Seite in websiteUrl)

    static func parse(_ data: Data) -> [Doc] {
        let p = DocFeedParser()
        let x = XMLParser(data: data)
        x.delegate = p
        x.parse()
        return p.docs
    }

    static func load(term: String) async -> [Doc] {
        guard let url = feedURL(term: term) else { return [] }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.setValue("SmartAF/1.0 (private Lern-App fuer macOS)", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: req) else { return [] }
        return parse(data)
    }
}

final class DocFeedParser: NSObject, XMLParserDelegate {
    private(set) var docs: [Docs.Doc] = []
    private var fields: [String: String] = [:]
    private var text = ""
    private var inItem = false

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return f
    }()

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String] = [:]) {
        if name == "item" { inItem = true; fields = [:] }
        text = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, foundCDATA data: Data) { text += String(decoding: data, as: UTF8.self) }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        guard inItem else { return }
        if name == "item" {
            inItem = false
            let page = URL(string: fields["websiteUrl"] ?? "") ?? URL(string: fields["link"] ?? "")
            guard let page, let title = fields["title"], !title.isEmpty else { return }
            docs.append(Docs.Doc(title: Plain.plain(title, limit: 300), topic: fields["category"] ?? "", channel: fields["dc:creator"] ?? "",
                                 summary: Plain.plain(fields["description"] ?? "", limit: 400),
                                 published: fields["pubDate"].flatMap { Self.dateFormatter.date(from: $0) } ?? .distantPast,
                                 minutes: (Int(fields["duration"] ?? "") ?? 0) / 60, page: page))
        } else {
            fields[name] = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}

@MainActor @Observable
final class DocsStore {
    static let shared = DocsStore()
    private(set) var results: [String: [Docs.Doc]] = [:]

    func load(term: String) async {
        guard results[term] == nil else { return }
        results[term] = Docs.pick(await Docs.load(term: term))
    }
}

struct DocsSection: View {
    let term: String?
    @Environment(AppModel.self) private var model
    @State private var store = DocsStore.shared

    var body: some View {
        if let term {
            let docs = store.results[term]
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Dokus", detail: "zu „\(term)“")
                if docs == nil {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Mediatheken werden durchsucht …").font(Theme.sans(12.5)).foregroundStyle(Theme.mute)
                    }
                } else if docs?.isEmpty == true {
                    Text("Keine passende Doku in den Mediatheken gefunden.").font(Theme.sans(12.5)).foregroundStyle(Theme.mute)
                }
                ForEach(docs ?? []) { d in
                    Button { model.read(ReaderTarget(url: d.page, title: d.title, source: d.channel)) } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: "film").font(.system(size: 20)).foregroundStyle(Theme.accent)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(d.channel).font(Theme.sans(11.5, weight: .semibold)).foregroundStyle(Theme.mute)
                                    if !d.topic.isEmpty, d.topic != d.title { Text(d.topic).font(Theme.sans(11.5)).foregroundStyle(Theme.mute).lineLimit(1) }
                                    Text("\(d.minutes) Min.").font(Theme.mono(11)).foregroundStyle(Theme.faint)
                                    if d.published != .distantPast {
                                        Text(d.published.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "de_AT"))))
                                            .font(Theme.mono(11)).foregroundStyle(Theme.faint)
                                    }
                                }
                                Text(d.title).font(Theme.serif(16.5, weight: .semibold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                                if !d.summary.isEmpty { Text(d.summary).font(Theme.serif(13.5)).foregroundStyle(Theme.mute).lineLimit(2) }
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Divider().overlay(Theme.line)
                }
                Text("Aus den Mediatheken von ORF, ARD, ZDF, arte, 3sat und phoenix (Suche über MediathekViewWeb). Abgespielt wird auf der Seite des Senders.")
                    .font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
            }
            .task(id: term) { await store.load(term: term) }
        }
    }
}
