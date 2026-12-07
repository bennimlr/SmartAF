import Foundation
import SwiftUI
import Observation

/// Persönlichkeiten: aktuelle Staats- und Regierungschefs und bedeutende historische Personen.
/// Alle Fakten kommen von Wikidata (frei nutzbar, CC0) über die öffentliche Abfrage-Schnittstelle;
/// zum Weiterlesen wird auf Britannica, bpb und Wikidata verlinkt. Keine KI-Texte.
struct Person: Codable, Identifiable, Hashable {
    enum Office: String, Codable {
        case staat, regierung
        /// Staatsoberhaupt und Regierungschef in einer Person (z. B. USA, Nigeria)
        case beides
    }

    let id: String            // Wikidata-ID, z. B. Q937
    var name: String          // deutscher Name, sonst englischer
    var nameEn: String
    var description: String?
    var birth: Date?
    var death: Date?
    var image: URL?
    /// Britannica-Pfad (Wikidata P1417), z. B. „biography/Albert-Einstein“
    var britannica: String?
    var sitelinks: Int
    // Nur bei aktuellen Amtsträgern
    var country: String? = nil
    var office: Office? = nil
    var since: Date? = nil

    var wikidataURL: URL { URL(string: "https://www.wikidata.org/wiki/\(id)")! }
    var britannicaURL: URL? { britannica.flatMap { URL(string: "https://www.britannica.com/" + $0) } }
    /// Kleines Bild über Wikimedia Commons
    var thumbnail: URL? {
        guard let image, var c = URLComponents(url: image, resolvingAgainstBaseURL: false) else { return nil }
        c.scheme = "https"
        c.queryItems = [URLQueryItem(name: "width", value: "240")]
        return c.url
    }

    var lifeText: String? {
        let y: (Date) -> String = { d in
            let yr = Calendar(identifier: .gregorian).component(.year, from: d)
            let era = Calendar(identifier: .gregorian).component(.era, from: d)
            return era == 0 ? "\(yr) v. Chr." : "\(yr)"
        }
        switch (birth, death) {
        case let (b?, d?): return "\(y(b)) – \(y(d))"
        case let (b?, nil): return "geb. \(y(b))"
        case let (nil, d?): return "gest. \(y(d))"
        default: return nil
        }
    }

    var officeText: String? {
        guard let office else { return nil }
        let title = switch office {
        case .staat: "Staatsoberhaupt"
        case .regierung: "Regierungschef/in"
        case .beides: "Staats- und Regierungschef/in"
        }
        guard let since else { return title }
        return "\(title) seit \(Calendar(identifier: .gregorian).component(.year, from: since))"
    }

    /// Nachname für die Suche in Schlagzeilen (letztes Wort, mindestens 4 Buchstaben)
    var searchKeys: [String] {
        var keys = Set([name.lowercased(), nameEn.lowercased()])
        for n in [name, nameEn] {
            if let last = n.split(separator: " ").last, last.count >= 4 { keys.insert(last.lowercased()) }
        }
        return Array(keys)
    }
}

enum People {
    struct Group: Codable, Identifiable { let id: String; let title: String; let symbol: String; let names: [String] }
    struct File: Codable { let note: String; let groups: [Group] }

    static let file: File = {
        guard let url = Bundle.main.url(forResource: "persoenlichkeiten", withExtension: "json", subdirectory: "data"),
              let data = try? Data(contentsOf: url), let f = try? JSONDecoder().decode(File.self, from: data) else {
            return File(note: "", groups: [])
        }
        return f
    }()

    static let endpoint = URL(string: "https://query.wikidata.org/sparql")!
    static let userAgent = "SmartAF/1.0 (private Lern-App fuer macOS)"

    static func sparqlString(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"@en"
    }

    /// Listeneintrag: „Name“ oder „Name|Q-Nummer“, wenn der englische Name auf Wikidata anders lautet
    static func entry(_ s: String) -> (name: String, qid: String?) {
        let parts = s.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        return (parts[0], parts.count > 1 ? parts[1] : nil)
    }

    static func historyQuery(names: [String]) -> String {
        let all = names.map(entry)
        let byLabel = all.filter { $0.qid == nil }.map { sparqlString($0.name) }.joined(separator: " ")
        let byID = all.compactMap { e in e.qid.map { "(\(sparqlString(e.name)) wd:\($0))" } }.joined(separator: " ")
        return """
        SELECT ?name ?p ?label ?desc ?birth ?death ?image ?brit ?sl WHERE {
          { VALUES ?name { \(byLabel) }
            { ?p rdfs:label ?name } UNION { ?p skos:altLabel ?name } }
          UNION
          { VALUES (?name ?p) { \(byID) } }
          ?p wdt:P31 wd:Q5; wikibase:sitelinks ?sl.
          OPTIONAL { ?p rdfs:label ?label FILTER(lang(?label) = "de") }
          OPTIONAL { ?p schema:description ?desc FILTER(lang(?desc) = "de") }
          OPTIONAL { ?p wdt:P569 ?birth }
          OPTIONAL { ?p wdt:P570 ?death }
          OPTIONAL { ?p wdt:P18 ?image }
          OPTIONAL { ?p wdt:P1417 ?brit }
        }
        """
    }

    /// Gleichbleibende Prüfsumme (hashValue ändert sich bei jedem Start), damit eine geänderte Liste neu geladen wird
    static func stableHash(_ s: String) -> String {
        var h: UInt64 = 5381
        for b in s.utf8 { h = (h &* 33) ^ UInt64(b) }
        return String(h, radix: 36)
    }

    static let leadersQuery = """
        SELECT ?iso ?office ?rank ?p ?label ?labelEn ?desc ?start ?image ?brit ?sl WHERE {
          hint:Query hint:optimizer "None".
          ?c wdt:P31 wd:Q6256; wdt:P297 ?iso.
          { ?c p:P35 ?st. ?st ps:P35 ?p. BIND("staat" AS ?office) }
          UNION
          { ?c p:P6 ?st. ?st ps:P6 ?p. BIND("regierung" AS ?office) }
          FILTER NOT EXISTS { ?st pq:P582 ?end }
          ?st wikibase:rank ?rank. FILTER(?rank != wikibase:DeprecatedRank)
          ?p wdt:P31 wd:Q5; wikibase:sitelinks ?sl.
          OPTIONAL { ?st pq:P580 ?start }
          OPTIONAL { ?p rdfs:label ?label FILTER(lang(?label) = "de") }
          OPTIONAL { ?p rdfs:label ?labelEn FILTER(lang(?labelEn) = "en") }
          OPTIONAL { ?p schema:description ?desc FILTER(lang(?desc) = "de") }
          OPTIONAL { ?p wdt:P18 ?image }
          OPTIONAL { ?p wdt:P1417 ?brit }
        }
        """

    // MARK: Antworten lesen

    struct Results: Decodable {
        struct Value: Decodable { let value: String }
        struct Inner: Decodable { let bindings: [[String: Value]] }
        let results: Inner
    }

    static func date(_ s: String?) -> Date? {
        guard var s else { return nil }
        // Wikidata: „1879-03-14T00:00:00Z“; vor Christus astronomisch gezählt („-0099“ = 100 v. Chr., Jahr 0 = 1 v. Chr.)
        var bc = false
        if s.hasPrefix("-") { bc = true; s.removeFirst() }
        let parts = s.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var c = DateComponents(); c.year = bc ? parts[0] + 1 : max(parts[0], 1); c.month = max(parts[1], 1); c.day = max(parts[2], 1); c.era = bc ? 0 : 1
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        return cal.date(from: c)
    }

    static func qid(_ uri: String) -> String { uri.components(separatedBy: "/").last ?? uri }

    /// Historische Personen: pro gesuchtem Namen der Eintrag mit den meisten Sprachversionen
    static func parseHistory(_ data: Data) -> [String: Person] {
        guard let r = try? JSONDecoder().decode(Results.self, from: data) else { return [:] }
        var best: [String: Person] = [:]
        for b in r.results.bindings {
            guard let name = b["name"]?.value, let p = b["p"]?.value else { continue }
            let sl = Int(b["sl"]?.value ?? "") ?? 0
            // Bedeutende Personen haben Artikel in vielen Sprachen; Namensvettern mit wenigen fallen weg
            guard sl >= 40 else { continue }
            let id = qid(p)
            if let cur = best[name], cur.id != id, cur.sitelinks >= sl { continue }
            if let cur = best[name], cur.id == id { // weitere Zeile derselben Person: Lücken füllen
                var c = cur
                c.image = c.image ?? b["image"].flatMap { URL(string: $0.value) }
                c.britannica = c.britannica ?? b["brit"]?.value
                best[name] = c
                continue
            }
            best[name] = Person(id: id, name: b["label"]?.value ?? name, nameEn: name, description: b["desc"]?.value,
                                birth: date(b["birth"]?.value), death: date(b["death"]?.value),
                                image: b["image"].flatMap { URL(string: $0.value) }, britannica: b["brit"]?.value, sitelinks: sl)
        }
        return best
    }

    /// Aktuelle Amtsträger: je Land und Amt; gibt es „bevorzugte“ Angaben, nur diese (sonst blieben Vorgänger ohne Enddatum stehen)
    static func parseLeaders(_ data: Data) -> [Person] {
        guard let r = try? JSONDecoder().decode(Results.self, from: data) else { return [] }
        struct Row { let person: Person; let preferred: Bool }
        var rows: [String: [Row]] = [:]
        for b in r.results.bindings {
            guard let iso = b["iso"]?.value, let off = b["office"].flatMap({ Person.Office(rawValue: $0.value) }), let p = b["p"]?.value else { continue }
            let id = qid(p)
            let key = "\(iso)|\(off.rawValue)"
            if rows[key]?.contains(where: { $0.person.id == id }) == true { continue }
            let en = b["labelEn"]?.value ?? id
            let person = Person(id: id, name: b["label"]?.value ?? en, nameEn: en, description: b["desc"]?.value,
                                birth: nil, death: nil, image: b["image"].flatMap { URL(string: $0.value) },
                                britannica: b["brit"]?.value, sitelinks: Int(b["sl"]?.value ?? "") ?? 0,
                                country: iso, office: off, since: date(b["start"]?.value))
            rows[key, default: []].append(Row(person: person, preferred: b["rank"]?.value.hasSuffix("PreferredRank") == true))
        }
        let all = rows.values.flatMap { list -> [Person] in
            let pref = list.filter(\.preferred)
            let keep = pref.isEmpty ? list : pref
            // Ohne Rangangabe: jüngster Amtsantritt zuerst, höchstens zwei (z. B. Andorra, San Marino)
            return Array(keep.map(\.person).sorted { ($0.since ?? .distantPast) > ($1.since ?? .distantPast) }.prefix(2))
        }
        // Wer beide Ämter hat, erscheint nur einmal
        var merged: [String: Person] = [:]
        for p in all {
            let key = "\(p.country ?? "")|\(p.id)"
            if var first = merged[key] {
                first.office = .beides
                first.since = [first.since, p.since].compactMap { $0 }.min()
                merged[key] = first
            } else {
                merged[key] = p
            }
        }
        return merged.values
        .sorted { ($0.country ?? "", $0.office?.rawValue ?? "") < ($1.country ?? "", $1.office?.rawValue ?? "") }
    }

    /// Wer an diesem Tag geboren oder gestorben ist
    static func onThisDay(_ people: [Person], date: Date) -> [(person: Person, born: Bool)] {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let local = Calendar.current.dateComponents([.month, .day], from: date)
        func same(_ d: Date?) -> Bool {
            guard let d else { return false }
            let c = cal.dateComponents([.month, .day], from: d)
            return c.month == local.month && c.day == local.day
        }
        var out: [(person: Person, born: Bool)] = []
        for p in people {
            if same(p.birth) { out.append((person: p, born: true)) }
            if same(p.death) { out.append((person: p, born: false)) }
        }
        return out
    }

    /// Amtsträger, die in den Schlagzeilen einer Meldung vorkommen
    static func mentioned(in titles: [String], leaders: [Person]) -> [Person] {
        let text = " " + titles.joined(separator: " ").lowercased() + " "
        return leaders.filter { p in
            p.searchKeys.contains { key in
                text.range(of: "(?<![\\p{L}])" + NSRegularExpression.escapedPattern(for: key) + "(?![\\p{L}])", options: .regularExpression) != nil
            }
        }
    }
}

@MainActor @Observable
final class PeopleStore {
    static let shared = PeopleStore()

    private(set) var leaders: [Person] = []
    /// Gruppe → Personen in der Reihenfolge der Liste
    private(set) var history: [String: [Person]] = [:]
    private(set) var loading = false
    private(set) var failed = false

    var allHistory: [Person] { People.file.groups.flatMap { history[$0.id] ?? [] } }

    private static func cache(_ name: String) -> URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("SmartAF", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(name)
    }

    func loadIfNeeded() async {
        guard leaders.isEmpty || history.isEmpty, !loading else { return }
        loading = true; defer { loading = false }
        // Nacheinander: Wikidata drosselt gleichzeitige Abfragen
        let ld = await fetch(People.leadersQuery, cache: "leaders.json", maxAge: 3 * 86400)
        let names = People.file.groups.flatMap(\.names)
        let historyQuery = People.historyQuery(names: names)
        // Cache-Name hängt an der Abfrage: ergänzte oder korrigierte Namen werden sofort geladen
        let historyCache = "persoenlichkeiten-\(People.stableHash(historyQuery)).json"
        var hd = await fetch(historyQuery, cache: historyCache, maxAge: 30 * 86400)
        if hd == nil {
            // Gedrosselt (HTTP 429): nach einer Minute noch einmal
            if let ld { leaders = People.parseLeaders(ld) }
            try? await Task.sleep(for: .seconds(65))
            hd = await fetch(historyQuery, cache: historyCache, maxAge: 30 * 86400)
        }
        if let ld { leaders = People.parseLeaders(ld) }
        if let hd {
            let byName = People.parseHistory(hd)
            history = Dictionary(uniqueKeysWithValues: People.file.groups.map { g in (g.id, g.names.compactMap { byName[People.entry($0).name] }) })
        }
        failed = leaders.isEmpty && history.isEmpty
    }

    private func fetch(_ query: String, cache name: String, maxAge: TimeInterval) async -> Data? {
        let file = Self.cache(name)
        let attrs = try? FileManager.default.attributesOfItem(atPath: file.path)
        let age = (attrs?[.modificationDate] as? Date).map { Date.now.timeIntervalSince($0) } ?? .infinity
        let cached = try? Data(contentsOf: file)
        if let cached, age < maxAge { return cached }
        var c = URLComponents(url: People.endpoint, resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "query", value: query), URLQueryItem(name: "format", value: "json")]
        var req = URLRequest(url: c.url!, timeoutInterval: 40)
        req.setValue(People.userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("application/sparql-results+json", forHTTPHeaderField: "Accept")
        if let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200 {
            try? data.write(to: file)
            return data
        }
        return cached
    }

    func leaders(of iso: String) -> [Person] {
        leaders.filter { $0.country == iso }.sorted { ($0.office == .regierung ? 1 : 0) < ($1.office == .regierung ? 1 : 0) }
    }
}
