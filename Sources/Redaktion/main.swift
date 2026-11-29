// Redaktion: runs in the cloud (GitHub Actions, every 30 minutes) and does the heavy news work once, with the same
// SmartAFCore code the Mac app uses: load every news feed, merge the same story from several outlets, assign
// Region / Land / Thema, trust and photo. The result ("Ausgabe") goes to Firestore (users/{uid}/tracker/news), where the
// phone (and later the Mac) only reads it. No AI here: sorting uses the keyword rules the Mac uses without Apple Intelligence.
//
// Environment: SMARTAF_CONNECT = connect code from Schicht Habits (optional; without it nothing is uploaded and only
// the default sources are used), OUT = path for a copy of the JSON (default edition.json).

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import SmartAFCore

let env = ProcessInfo.processInfo.environment
let outPath = env["OUT"] ?? "edition.json"
let now = Date()
let hours = 48.0

func log(_ s: String) { FileHandle.standardError.write((s + "\n").data(using: .utf8)!) }

// MARK: connection and sources

var client: FirestoreClient?
var progress = LearnProgress()
if let raw = env["SMARTAF_CONNECT"], !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
    if let parsed = Redaktion.parseConnect(raw) {
        let c = FirestoreClient(refreshToken: parsed.token, uid: parsed.uid)
        do {
            try await c.signIn()
            client = c
            if let doc = try await c.get("tracker/smartaf", fields: ["data"]), let json = doc["data"] as? String,
               let p = try? JSONDecoder().decode(LearnProgress.self, from: Data(json.utf8)) {
                progress = p
                log("Fortschritt geladen (eigene Quellen und Abos übernommen)")
            }
        } catch {
            log("Anmeldung fehlgeschlagen: \(error) – es wird nichts hochgeladen")
        }
    } else {
        log("SMARTAF_CONNECT ist kein gültiger Code – es wird nichts hochgeladen")
    }
} else {
    log("Kein SMARTAF_CONNECT – Probelauf mit den Standardquellen, ohne Upload")
}

let sources = SourceCatalog.sources(for: "news", progress)
let languages = Dictionary(sources.map { ($0.id, $0.language) }, uniquingKeysWith: { a, _ in a })
log("\(sources.count) News-Quellen")

// MARK: fetch

func fetch(_ s: ContentSource) async -> [FeedItem] {
    let urlString: String
    switch s.kind {
    case .feed, .podcast: urlString = s.value
    case .youtube:
        guard s.value.hasPrefix("UC"), s.value.count == 24 else { return [] }
        urlString = YouTube.feedURL(channelID: s.value).absoluteString
    }
    guard let url = URL(string: urlString) else { return [] }
    var req = URLRequest(url: url, timeoutInterval: 20)
    req.setValue("SmartAF/1.0 (feed reader)", forHTTPHeaderField: "User-Agent")
    guard let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200 else {
        log("  ✗ \(s.name)")
        return []
    }
    return FeedParser.parse(data, sourceName: s.name, isVideo: s.kind == .youtube).map {
        var item = $0
        item.sourceID = s.id
        if s.paid { item.paid = true }
        return item
    }
}

var all: [FeedItem] = []
await withTaskGroup(of: [FeedItem].self) { group in
    var running = 0
    for s in sources {
        if running >= 8, let items = await group.next() { all += items; running -= 1 }
        group.addTask { await fetch(s) }
        running += 1
    }
    for await items in group { all += items }
}

// News as on the Mac: not older than the window, no Shorts, each link once, newest first
var seenLinks = Set<String>()
let items = all
    .filter { f in
        guard let d = f.published else { return true }
        return now.timeIntervalSince(d) <= hours * 3600
    }
    .filter { !YouTube.isShort($0) && seenLinks.insert($0.id).inserted }
    .sorted { ($0.published ?? .distantPast) > ($1.published ?? .distantPast) }
log("\(items.count) Meldungen aus den letzten \(Int(hours)) Stunden")

// MARK: stories

var clusters = StoryClusters.build(items, labels: [:], minOutlets: 1, limit: 100_000)

// The same story across languages ("Mike Love" at BBC and ZDF): merge clusters that share proper names
// (≥ 3, or 2 with some word overlap), as the Android app does
do {
    var merged: [StoryClusters.Cluster] = []
    var info: [(names: Set<String>, words: Set<String>)] = []
    for c in clusters {
        let names = c.items.prefix(4).reduce(into: Set<String>()) { $0.formUnion(Facets.names($1.title)) }
        let words = Contrast.keywords(c.main.title + " " + String(c.main.summary.prefix(120)))
        if let i = info.indices.first(where: { i in
            let shared = names.intersection(info[i].names).count
            return shared >= 3 || (shared >= 2 && Contrast.similarity(words, info[i].words) >= 0.08)
        }) {
            merged[i].items += c.items
            info[i].names.formUnion(names)
        } else {
            merged.append(c)
            info.append((names, words))
        }
    }
    log("Über Sprachen zusammengeführt: \(clusters.count) → \(merged.count) Geschichten")
    clusters = merged
}
func importance(_ c: StoryClusters.Cluster) -> Double {
    let age = now.timeIntervalSince(c.freshest ?? .distantPast) / 3600
    return Double(c.outlets.count) * 2 + 2.5 - min(3, age / 12)
}
clusters.sort { importance($0) > importance($1) }

// MARK: photos (feed image, else the article's og:image for the first stories)

func ogImage(_ link: String) async -> String? {
    guard let url = URL(string: link) else { return nil }
    var req = URLRequest(url: url, timeoutInterval: 12)
    req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
    guard let (data, _) = try? await URLSession.shared.data(for: req),
          let html = String(data: data.prefix(200_000), encoding: .utf8) ?? String(data: data.prefix(200_000), encoding: .isoLatin1) else { return nil }
    return Redaktion.metaImage(html)
}

var images: [String: String] = [:]
for c in clusters { if let img = c.items.lazy.compactMap(\.imageURL).first(where: { $0.hasPrefix("http") }) { images[c.id] = img } }
let needPhoto = clusters.prefix(150).filter { images[$0.id] == nil }
await withTaskGroup(of: (String, String?).self) { group in
    var running = 0
    for c in needPhoto {
        if running >= 8, let (id, img) = await group.next() { if let img { images[id] = img }; running -= 1 }
        let link = c.main.link, id = c.id
        group.addTask { (id, await ogImage(link)) }
        running += 1
    }
    for await (id, img) in group { if let img { images[id] = img } }
}

// MARK: edition

let iso = ISO8601DateFormatter()
var stories: [Edition.Story] = clusters.map { c in
    let f = c.main
    let ressort = Ressort.of(source: f.sourceName, language: languages[f.sourceID ?? ""] ?? "de", topic: nil)
    let country = Redaktion.country(f.sourceName)
    let region = Redaktion.region(country: country, ressort: ressort)
    let topic = Redaktion.topic(f, ressort: ressort)
    var seenOutlets = Set<String>()
    let outlets: [Edition.Outlet] = c.items.compactMap { item in
        guard seenOutlets.insert(ContrastRanking.outlet(item.sourceName)).inserted else { return nil }
        let o = OutletCatalog.shared.outlet(for: item.sourceName)
        let trust = o.flatMap { TrustScore.base($0)?.value }.map { (($0 * 10).rounded()) / 10 }
        var leaning: String?
        if case let .rated(value, label, _) = TrustScore.leaning(source: item.sourceName, topicId: "news") { leaning = label; _ = value }
        return Edition.Outlet(name: item.sourceName, title: item.title, url: item.link, country: Redaktion.country(item.sourceName),
                              trust: trust, leaning: leaning, paid: item.isPaid ? true : nil)
    }
    let count = outlets.count
    let regions = Facets.regions(title: f.title, summary: f.summary, source: f.sourceName)
    let theme = Facets.topic(title: f.title, summary: f.summary, source: f.sourceName)
    let celebrity = Facets.isCelebrity(title: f.title, summary: f.summary)
    let lowValue = Facets.isLowValue(f.title)
    let fresh = c.freshest.map { now.timeIntervalSince($0) < 3 * 3600 } ?? false
    let breaking = (count >= 5 && fresh) || ["eilmeldung", "breaking"].contains { f.title.lowercased().contains($0) }
    // Relevant: several independent outlets, or Austria (always); Sport and celebrities only when filtered;
    // sport results, weather and police briefs only when many outlets carry them
    let austria = regions.contains("Österreich") || region == "Österreich"
    let relevant = theme != "Sport" && topic != "Sport" && !celebrity && (count >= 2 || austria) && (!lowValue || count >= 3)
    return Edition.Story(id: c.id, title: f.title, teaser: Redaktion.short(f.summary, 280), url: f.link, source: f.sourceName,
                         published: f.published.map { iso.string(from: $0) }, image: images[c.id], outlets: outlets, count: count,
                         region: region, country: country, topic: topic, ressort: ressort.rawValue, relevant: relevant,
                         importance: (importance(c) * 100).rounded() / 100,
                         regions: regions, theme: theme, mediaCountry: Facets.mediaCountry(f.sourceName), celebrity: celebrity ? true : nil,
                         lowValue: lowValue ? true : nil, breaking: breaking ? true : nil)
}

var edition = Edition(version: 2, updated: iso.string(from: now), hours: Int(hours), sources: sources.count, stories: stories)
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
var data = try encoder.encode(edition)
// Firestore allows 1 MiB per document: drop the least important stories until it fits
while data.count > 900_000, !stories.isEmpty {
    stories.removeLast(max(1, stories.count / 20))
    edition.stories = stories
    data = try encoder.encode(edition)
}
try data.write(to: URL(fileURLWithPath: outPath))
let relevantCount = stories.filter(\.relevant).count
let byTheme = Dictionary(grouping: stories.filter(\.relevant), by: \.theme).mapValues(\.count).sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")
log("Relevant nach Thema: \(byTheme)")
log("Ausgabe: \(stories.count) Geschichten, davon \(relevantCount) relevant, \(images.count) mit Foto, \(data.count / 1024) KB → \(outPath)")

for st in stories.prefix(12) {
    log("  \(st.count)× \(st.breaking == true ? "EIL " : "")[\(st.regions.joined(separator: "/")) · \(st.theme)] \(st.title.prefix(90)) – \(st.outlets.map(\.name).joined(separator: ", ").prefix(80))")
}

// One-off check for the sync redesign: may the app write its own collection under users/{uid}/? (logs only)
if env["PROBE"] == "1", let client {
    for path in ["smartaf/probe", "smartafItems/probe", "tracker/smartaf-probe"] {
        do {
            try await client.commit([.set(path: path, fields: ["probe": iso.string(from: now)])])
            log("PROBE \(path): schreiben erlaubt")
        } catch { log("PROBE \(path): \(error)") }
    }
}

if env["DRY_RUN"] == "1" { log("Probelauf (push): nichts hochgeladen") } else if let client {
    let json = String(data: data, encoding: .utf8) ?? "{}"
    do {
        try await client.commit([.set(path: "tracker/news", fields: ["data": json, "updated": edition.updated, "app": "SmartAF Redaktion"])])
        log("In Firestore gespeichert (tracker/news)")
    } catch {
        log("Speichern fehlgeschlagen: \(error)")
        exit(1)
    }
}
