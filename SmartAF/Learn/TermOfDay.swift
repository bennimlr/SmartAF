import SwiftUI

/// Begriff des Tages: ein wichtiger Begriff aus Politik oder Wirtschaft, erklärt von der Quelle selbst
/// (bpb Politiklexikon, Bundesbank-Glossar). Die App zeigt nur den Einleitungssatz der Quelle und verlinkt den Eintrag.
enum TermOfDay {
    struct Source: Codable, Hashable { let id: String; let name: String; let index: String; let linkPrefix: String }
    struct Entry: Codable, Hashable { let term: String; let source: String; var url: String? }
    struct File: Codable { let sources: [Source]; let terms: [Entry] }

    static let file: File = {
        guard let url = Bundle.main.url(forResource: "begriffe", withExtension: "json", subdirectory: "data"),
              let data = try? Data(contentsOf: url),
              let f = try? JSONDecoder().decode(File.self, from: data) else { return File(sources: [], terms: []) }
        return f
    }()

    static func normalized(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "de"))
            .replacingOccurrences(of: "-", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Einträge im Lexikon-Verzeichnis: Linktext → Adresse
    static func parseIndex(_ html: String, base: URL, linkPrefix: String) -> [String: URL] {
        let pattern = #"<a[^>]+href="([^"]*"# + NSRegularExpression.escapedPattern(for: linkPrefix) + #"\d+/[^"]+)"[^>]*>(.*?)</a>"#
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive]) else { return [:] }
        var out: [String: URL] = [:]
        for m in re.matches(in: html, range: NSRange(html.startIndex..., in: html)) {
            guard let h = Range(m.range(at: 1), in: html), let t = Range(m.range(at: 2), in: html),
                  let url = URL(string: String(html[h]), relativeTo: base)?.absoluteURL else { continue }
            let text = Plain.plain(String(html[t]))
            guard !text.isEmpty else { continue }
            out[normalized(text)] = out[normalized(text)] ?? url
        }
        return out
    }

    /// Name aus der Liste im Verzeichnis finden: genau, oder mit Abkürzung dahinter („Vereinte Nationen (UN)“)
    static func resolve(_ term: String, in index: [String: URL]) -> URL? {
        let n = normalized(term)
        if let u = index[n] { return u }
        return index.first { $0.key.hasPrefix(n + " (") || $0.key.hasPrefix(n + ",") }?.value
    }

    /// Stabile Reihenfolge: jeden Tag der nächste Begriff, gemischt über beide Quellen
    static func pick(_ candidates: [(Entry, URL)], date: Date) -> (Entry, URL)? {
        guard !candidates.isEmpty else { return nil }
        let order = candidates.sorted { People.stableHash($0.0.term) < People.stableHash($1.0.term) }
        let day = Int(Calendar.current.startOfDay(for: date).timeIntervalSince1970 / 86400)
        return order[((day % order.count) + order.count) % order.count]
    }

    /// Einleitung des Eintrags aus der Seitenbeschreibung (description / og:description)
    static func excerpt(in html: String) -> String? {
        let patterns = [
            #"<meta[^>]+(?:name|property)=["'](?:og:)?description["'][^>]*content=["']([^"']{40,})["']"#,
            #"<meta[^>]+content=["']([^"']{40,})["'][^>]*(?:name|property)=["'](?:og:)?description["']"#,
        ]
        for p in patterns {
            guard let re = try? NSRegularExpression(pattern: p, options: [.caseInsensitive]),
                  let m = re.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
                  let r = Range(m.range(at: 1), in: html) else { continue }
            let text = Plain.plain(String(html[r]))
            if text.count >= 40, !text.lowercased().hasPrefix("deutschsprachige homepage") { return text }
        }
        return nil
    }
}

@MainActor @Observable
final class TermOfDayStore {
    static let shared = TermOfDayStore()

    struct Today: Equatable { let term: String; let source: String; let url: URL; let excerpt: String? }
    private(set) var today: Today?
    private(set) var loading = false
    private var day: Date?

    func load(for date: Date = .now) async {
        let d = Calendar.current.startOfDay(for: date)
        guard day != d, !loading else { return }
        loading = true
        defer { loading = false }
        var candidates: [(TermOfDay.Entry, URL)] = TermOfDay.file.terms.compactMap { e in e.url.flatMap(URL.init(string:)).map { (e, $0) } }
        // Namen ohne feste Adresse im Verzeichnis der Quelle suchen
        for s in TermOfDay.file.sources {
            let open = TermOfDay.file.terms.filter { $0.source == s.id && $0.url == nil }
            guard !open.isEmpty, let base = URL(string: s.index), let html = await Self.get(base) else { continue }
            let index = TermOfDay.parseIndex(html, base: base, linkPrefix: s.linkPrefix)
            candidates += open.compactMap { e in TermOfDay.resolve(e.term, in: index).map { (e, $0) } }
        }
        guard let (entry, url) = TermOfDay.pick(candidates, date: d) else { return }
        let name = TermOfDay.file.sources.first { $0.id == entry.source }?.name ?? entry.source
        today = Today(term: entry.term, source: name, url: url, excerpt: nil)
        day = d
        if let html = await Self.get(url), let text = TermOfDay.excerpt(in: html) {
            today = Today(term: entry.term, source: name, url: url, excerpt: text)
        }
    }

    private static func get(_ url: URL) async -> String? {
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.setValue("text/html", forHTTPHeaderField: "Accept")
        guard let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return String(decoding: data, as: UTF8.self)
    }
}

/// Karte auf „Heute“
struct TermOfDayCard: View {
    let date: Date
    @Environment(AppModel.self) private var model
    @State private var store = TermOfDayStore.shared
    @State private var glossary = Glossary.shared

    var body: some View {
        Group {
            if let t = store.today {
                VStack(alignment: .leading, spacing: 10) {
                    Kicker(text: "Begriff des Tages", color: Theme.accent).usageSection("Begriff des Tages")
                    Text(t.term).font(Theme.serif(26, weight: .bold))
                    if let e = t.excerpt {
                        Text("„\(e)“").font(Theme.serif(16)).foregroundStyle(Theme.fg.opacity(0.85)).lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("Quelle: \(t.source)").font(Theme.sans(11)).foregroundStyle(Theme.faint)
                    HStack(spacing: 10) {
                        Button { model.read(ReaderTarget(url: t.url, title: "\(t.term) – \(t.source)", source: t.source)) } label: {
                            Label("Erklärung lesen", systemImage: "book")
                        }
                        .buttonStyle(.borderedProminent)
                        Button {
                            glossary.add(t.term, url: t.url, itemTitle: t.source)
                        } label: {
                            Label(glossary.contains(t.term) ? "Im Glossar" : "Ins Glossar", systemImage: glossary.contains(t.term) ? "checkmark" : "plus")
                        }
                        .disabled(glossary.contains(t.term))
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityIdentifier("begriff-des-tages")
            } else {
                // Platzhalter ohne Höhe: ein leerer Group würde .task nie starten
                Color.clear.frame(height: 0)
            }
        }
        .task(id: Calendar.current.startOfDay(for: date)) { await store.load(for: date) }
    }
}
