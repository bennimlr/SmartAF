import SwiftUI
import SwiftData

/// Wissenskarte: was du schon gelernt und gelesen hast, als Netz aus Lernkategorien, Begriffen und Ländern.
/// Alles wird aus deinem Verlauf, deinen Markierungen, Notizen, dem Glossar und den Lernpaketen abgeleitet.
/// Kategorien ohne Aktivität sind Lücken; dazu schlägt die Karte eine Quelle aus dem Katalog vor.
enum KnowledgeMap {
    enum Kind { case category, concept, country }

    struct Node: Identifiable, Hashable {
        let id: String
        let label: String
        let kind: Kind
        var weight: Int
        var color: String?
    }

    struct Edge: Hashable {
        let a: String
        let b: String
    }

    struct Map {
        var nodes: [Node]
        var edges: [Edge]
        /// Kategorien ohne Aktivität
        var gaps: [LearnCategory]
        var isEmpty: Bool { nodes.allSatisfy { $0.kind == .category && $0.weight == 0 } }
    }

    /// Was du gemacht hast
    struct Activity {
        /// Verlauf-Schlüssel (History.key) geöffneter Seiten
        var opened: Set<String> = []
        /// Titel von gelesenen Meldungen, markierten Seiten, Notizen, Glossar-Begriffen und Lernpaketen
        var titles: [String] = []
    }

    static func build(_ activity: Activity, catalog: LearningCatalog = .shared, maxConcepts: Int = 14, maxCountries: Int = 8) -> Map {
        // Kategorien: geöffnete Lernquellen zählen
        var catWeight: [String: Int] = [:]
        for c in catalog.categories {
            catWeight[c.id] = c.resources.filter { activity.opened.contains(History.key($0.url)) || ($0.feed.map { activity.opened.contains(History.key($0)) } ?? false) }.count
        }
        // Begriffe und Länder aus den Titeln; gemeinsames Vorkommen verbindet sie
        var conceptWeight: [String: Int] = [:]
        var countryWeight: [String: Int] = [:]
        var pairs: [Edge: Int] = [:]
        for t in activity.titles {
            let cs = Background.concepts(in: t).map(\.label)
            let ls = Geo.countries(in: t)
            for c in cs { conceptWeight[c, default: 0] += 1 }
            for l in ls { countryWeight[l, default: 0] += 1 }
            for c in cs { for l in ls { pairs[Edge(a: "c:" + c, b: "l:" + l), default: 0] += 1 } }
        }
        let concepts = conceptWeight.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(maxConcepts)
        let countries = countryWeight.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(maxCountries)

        // Begriff gehört zu Kategorien, deren Quellen seine Schlagwörter tragen; Aktivität färbt auf die Kategorie ab
        var edges: [Edge] = []
        for (label, w) in concepts {
            guard let concept = Background.concepts.first(where: { $0.label == label }) else { continue }
            for c in catalog.categories where c.resources.contains(where: { !Set($0.tags).isDisjoint(with: concept.tags) }) {
                edges.append(Edge(a: "k:" + c.id, b: "c:" + label))
                catWeight[c.id, default: 0] += w
            }
        }
        let shownCountries = Set(countries.map(\.key))
        let shownConcepts = Set(concepts.map(\.key))
        for (e, _) in pairs {
            let c = String(e.a.dropFirst(2)), l = String(e.b.dropFirst(2))
            if shownConcepts.contains(c), shownCountries.contains(l) { edges.append(e) }
        }

        var nodes = catalog.categories.map { Node(id: "k:" + $0.id, label: $0.title, kind: .category, weight: catWeight[$0.id] ?? 0, color: $0.color) }
        nodes += concepts.map { Node(id: "c:" + $0.key, label: $0.key, kind: .concept, weight: $0.value) }
        nodes += countries.map { Node(id: "l:" + $0.key, label: Geo.byID[$0.key]?.name ?? $0.key, kind: .country, weight: $0.value) }
        let gaps = catalog.categories.filter { (catWeight[$0.id] ?? 0) == 0 }
        return Map(nodes: nodes, edges: Array(Set(edges)).sorted { ($0.a, $0.b) < ($1.a, $1.b) }, gaps: gaps)
    }

    /// Beispiel-Aktivität nach monatelanger Nutzung (nur für Screenshots, -demoKnowledge YES):
    /// in 9 von 12 Kategorien Quellen geöffnet, dazu viele gelesene Meldungen und Markierungen
    static func demoActivity(catalog: LearningCatalog = .shared) -> Activity {
        var a = Activity()
        for (i, c) in catalog.categories.enumerated() where i % 4 != 3 {
            for r in c.resources.prefix(2 + i % 3) { a.opened.insert(History.key(r.url)) }
        }
        let titles = [
            "EZB senkt Leitzins: Inflation im Euroraum sinkt weiter", "Inflation in Österreich steigt im November",
            "Fed hält Zinsen stabil, Arbeitsmarkt in den USA kühlt ab", "Deutschland: Konjunktur stagniert, Rezession droht",
            "Ukraine: Russland greift Energieanlagen an", "Waffenruhe in der Ukraine? Verhandlungen in Genf",
            "Nahost: Israel und Hamas verhandeln über Geiseln", "Iran droht mit Ausstieg aus dem Atomabkommen",
            "Wahl in Frankreich: Rechtspopulisten vorn", "Bundestagswahl: Koalitionsverhandlungen in Berlin",
            "Klimakonferenz: Einigung auf Ausstieg aus Kohle", "Hitzewelle in Italien und Spanien, Klima als Ursache",
            "Energiewende: Österreich baut Windkraft aus", "China: Exporte brechen ein, Handelsstreit mit den USA",
            "Zölle: USA und China verschärfen Handelskonflikt", "Menschenrechte: UN kritisiert Lage in China",
            "Raumfahrt: ESA startet neue Mondmission", "Gesundheit: WHO warnt vor neuer Pandemie",
            "Datenschutz: EU verhängt Strafe gegen Meta", "Armut in Großbritannien auf Rekordhoch",
            "Ungleichheit in den USA wächst weiter", "Nato-Gipfel: Mehr Geld für Verteidigung, Krieg in Europa",
            "Russland: Wahl ohne Opposition", "Inflation in Großbritannien: Bank of England reagiert",
        ]
        a.titles = titles + titles.prefix(10)
        return a
    }

    /// Positionen: Kategorien außen im Kreis, Begriffe in der Mitte zwischen ihren Kategorien, Länder innen
    static func layout(_ map: Map, size: CGSize) -> [String: CGPoint] {
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        // Ellipse statt Kreis: in die Breite ist mehr Platz für Beschriftungen
        let ry = size.height / 2 - 46
        let rx = max(ry, min(size.width / 2 - 110, ry * 1.9))
        func point(_ a: CGFloat, _ f: CGFloat) -> CGPoint { CGPoint(x: c.x + rx * f * cos(a), y: c.y + ry * f * sin(a)) }
        var pos: [String: CGPoint] = [:]
        var angle: [String: CGFloat] = [:]
        let cats = map.nodes.filter { $0.kind == .category }
        for (i, n) in cats.enumerated() {
            let a = CGFloat(i) / CGFloat(max(cats.count, 1)) * 2 * .pi - .pi / 2
            angle[n.id] = a
            pos[n.id] = point(a, 1)
        }
        // Begriffe auf einem inneren Ring, gleichmäßig verteilt; die Reihenfolge folgt der Richtung ihrer Kategorien,
        // damit Verbindungen kurz bleiben. Abwechselnd etwas weiter innen/außen, damit sich Beschriftungen nicht berühren.
        func preferred(_ id: String) -> CGFloat {
            let linked = map.edges.filter { $0.b == id && $0.a.hasPrefix("k:") }.compactMap { angle[$0.a] }
            guard !linked.isEmpty else { return 0 }
            let x = linked.map { cos($0) }.reduce(0, +), y = linked.map { sin($0) }.reduce(0, +)
            return atan2(y, x)
        }
        func ring(_ nodes: [Node], factor: CGFloat, stagger: CGFloat, offset: CGFloat) {
            let ordered = nodes.map { ($0, preferred($0.id)) }.sorted { $0.1 != $1.1 ? $0.1 < $1.1 : $0.0.id < $1.0.id }
            let start = ordered.first?.1 ?? 0
            for (i, (n, _)) in ordered.enumerated() {
                let a = start + offset + CGFloat(i) / CGFloat(max(ordered.count, 1)) * 2 * .pi
                pos[n.id] = point(a, factor + (i % 2 == 0 ? 0 : stagger))
            }
        }
        ring(map.nodes.filter { $0.kind == .concept }, factor: 0.6, stagger: 0.12, offset: 0)
        ring(map.nodes.filter { $0.kind == .country }, factor: 0.26, stagger: 0.08, offset: .pi / 9)
        return pos
    }
}

struct KnowledgeMapSection: View {
    @Environment(AppModel.self) private var model
    @Environment(NewsStore.self) private var news
    @Environment(PackStore.self) private var packs
    @Query private var highlights: [Highlight]
    @Query private var notes: [Note]

    private var activity: KnowledgeMap.Activity {
        // Für Screenshots: so sieht die Karte nach langer Nutzung aus
        if UserDefaults.standard.bool(forKey: "demoKnowledge") { return KnowledgeMap.demoActivity() }
        var a = KnowledgeMap.Activity()
        a.opened = Set(History.shared.entries.filter { $0.value.progress > 0.2 || $0.value.done }.keys)
        for s in news.stories { for art in s.articles where a.opened.contains(History.key(art.link)) { a.titles.append(art.title) } }
        a.titles += Set(highlights.map(\.itemTitle)).sorted()
        a.titles += notes.map { [$0.itemTitle ?? "", $0.title, $0.body].joined(separator: " ") }
        a.titles += Glossary.shared.terms.map(\.term)
        a.titles += packs.packs.filter { packs.progress($0).done > 0 }.map { ([$0.title] + $0.steps.map(\.title)).joined(separator: " ") }
        return a
    }

    var body: some View {
        let map = KnowledgeMap.build(activity)
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Wissenskarte", detail: "aus deinem Verlauf, Markierungen, Notizen und Glossar")
            if map.isEmpty {
                Text("Noch leer. Sobald du Lernquellen öffnest, markierst oder Begriffe sammelst, wächst hier dein Netz.")
                    .font(Theme.sans(13)).foregroundStyle(Theme.mute)
            } else {
                KnowledgeMapCanvas(map: map).frame(height: 520)
                    .background(Theme.raise.opacity(0.5), in: RoundedRectangle(cornerRadius: 14))
                HStack(spacing: 16) {
                    legend(Theme.accent, "Kategorie")
                    legend(Theme.amber, "Begriff")
                    legend(Theme.good, "Land")
                    legend(Theme.faint, "Lücke (noch nichts gelernt)")
                }
            }
            if !map.gaps.isEmpty {
                Text("Lücken").font(Theme.sans(12, weight: .semibold)).foregroundStyle(Theme.mute).padding(.top, 4)
                ForEach(map.gaps.prefix(4)) { c in
                    if let r = c.resources.first {
                        HStack(spacing: 8) {
                            Text(c.title).font(Theme.sans(13, weight: .semibold)).frame(width: 130, alignment: .leading)
                            Button { model.read(r.target) } label: { Text("Einstieg: \(r.title) (\(r.source))").lineLimit(1) }
                                .buttonStyle(.plain).font(Theme.sans(12.5)).foregroundStyle(Theme.accent)
                        }
                    }
                }
            }
        }
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(text).font(Theme.sans(11.5)).foregroundStyle(Theme.mute)
        }
    }
}

struct KnowledgeMapCanvas: View {
    let map: KnowledgeMap.Map
    @Environment(AppModel.self) private var model

    var body: some View {
        GeometryReader { geo in
            let pos = KnowledgeMap.layout(map, size: geo.size)
            let maxW = Double(max(map.nodes.map(\.weight).max() ?? 1, 1))
            ZStack {
                Canvas { ctx, _ in
                    for e in map.edges {
                        guard let a = pos[e.a], let b = pos[e.b] else { continue }
                        var p = Path(); p.move(to: a); p.addLine(to: b)
                        ctx.stroke(p, with: .color(Theme.line), lineWidth: 1)
                    }
                }
                ForEach(map.nodes) { n in
                    if let p = pos[n.id] {
                        let d = n.weight == 0 ? 12 : 12 + 26 * sqrt(Double(n.weight) / maxW)
                        VStack(spacing: 3) {
                            Circle()
                                .fill(fill(n))
                                .overlay(Circle().strokeBorder(n.weight == 0 ? Theme.faint : .clear, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
                                .frame(width: d, height: d)
                            Text(n.label).font(Theme.sans(n.kind == .category ? 11.5 : 10.5, weight: n.kind == .category ? .semibold : .regular))
                                .foregroundStyle(n.weight == 0 ? Theme.faint : Theme.fg).lineLimit(1).fixedSize()
                        }
                        .position(p)
                        .onTapGesture { tap(n) }
                        .help(n.weight == 0 ? "\(n.label): noch nichts gelernt" : "\(n.label): \(n.weight)")
                    }
                }
            }
        }
    }

    private func fill(_ n: KnowledgeMap.Node) -> Color {
        guard n.weight > 0 else { return .clear }
        switch n.kind {
        case .category: return n.color.map(hexColor) ?? Theme.accent
        case .concept: return Theme.amber.opacity(0.85)
        case .country: return Theme.good.opacity(0.8)
        }
    }

    private func tap(_ n: KnowledgeMap.Node) {
        switch n.kind {
        case .category: model.learnCategoryID = String(n.id.dropFirst(2))
        case .country:
            model.newsFilter = NewsFilter(country: String(n.id.dropFirst(2)))
            model.tab = .news
        case .concept: break
        }
    }
}
