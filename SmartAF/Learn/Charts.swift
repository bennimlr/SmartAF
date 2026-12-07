import SwiftUI

/// Erklär-Grafiken von Our World in Data (Universität Oxford / Global Change Data Lab, CC BY):
/// zu den Begriffen einer Meldung oder eines Lernpakets die passende Grafik, mit den Ländern der Meldung.
/// Die Grafik selbst (mit Titel, Quelle und Fußnote) kommt fertig von Our World in Data.
struct ExplainerChart: Codable, Hashable, Identifiable {
    let concept: String
    let slug: String
    let title: String
    /// Grafik zeigt die Welt, keine Länderauswahl
    let world: Bool
    var id: String { slug }
}

enum ExplainerCharts {
    struct File: Codable { let charts: [ExplainerChart] }

    static let all: [ExplainerChart] = {
        guard let url = Bundle.main.url(forResource: "grafiken", withExtension: "json", subdirectory: "data"),
              let data = try? Data(contentsOf: url),
              let f = try? JSONDecoder().decode(File.self, from: data) else { return [] }
        return f.charts
    }()

    /// Grafiken zu einem Text: Begriffe aus dem Titel zuerst, jede Grafik nur einmal
    static func charts(title: String, text: String = "", list: [ExplainerChart] = all, limit: Int = 2) -> [ExplainerChart] {
        var labels = Background.concepts(in: title).map(\.label)
        for c in Background.concepts(in: text).map(\.label) where !labels.contains(c) { labels.append(c) }
        var seen = Set<String>()
        var out: [ExplainerChart] = []
        for l in labels {
            for c in list where c.concept == l && seen.insert(c.slug).inserted { out.append(c) }
        }
        return Array(out.prefix(limit))
    }

    /// Länder für Our World in Data: englische Namen (z. B. „Austria“), dazu immer die Welt zum Vergleich
    static func entities(_ countries: [String]) -> String {
        let en = Locale(identifier: "en_US")
        let names = countries.prefix(3).compactMap { en.localizedString(forRegionCode: $0) }
        return (names + ["World"]).joined(separator: "~")
    }

    static func imageURL(_ c: ExplainerChart, countries: [String]) -> URL? {
        var comps = URLComponents(string: "https://ourworldindata.org/grapher/\(c.slug).png")
        var q = [URLQueryItem(name: "imPreset", value: "og")]
        if !c.world { q.insert(URLQueryItem(name: "country", value: entities(countries)), at: 0) }
        comps?.queryItems = q
        return comps?.url
    }

    static func pageURL(_ c: ExplainerChart, countries: [String]) -> URL? {
        var comps = URLComponents(string: "https://ourworldindata.org/grapher/\(c.slug)")
        if !c.world { comps?.queryItems = [URLQueryItem(name: "country", value: entities(countries))] }
        return comps?.url
    }
}

/// Abschnitt „In Zahlen“: eine oder zwei Grafiken, Klick öffnet die interaktive Grafik
struct ChartsSection: View {
    let charts: [ExplainerChart]
    var countries: [String] = []
    @Environment(AppModel.self) private var model

    var body: some View {
        if !charts.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "In Zahlen", detail: "Our World in Data")
                ForEach(charts) { c in
                    Button {
                        if let u = ExplainerCharts.pageURL(c, countries: countries) { model.read(ReaderTarget(url: u, title: c.title, source: "Our World in Data")) }
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("passt zu: \(c.concept)").font(Theme.sans(10.5, weight: .medium)).foregroundStyle(Theme.amber)
                            AsyncImage(url: ExplainerCharts.imageURL(c, countries: countries)) { phase in
                                if let image = phase.image {
                                    image.resizable().scaledToFit()
                                } else if phase.error != nil {
                                    Text("Grafik „\(c.title)“ konnte nicht geladen werden.").font(Theme.sans(12)).foregroundStyle(Theme.mute)
                                        .frame(maxWidth: .infinity, minHeight: 80)
                                } else {
                                    ProgressView().frame(maxWidth: .infinity, minHeight: 200)
                                }
                            }
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 8))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
                        }
                    }
                    .buttonStyle(.plain)
                    .help("Interaktive Grafik öffnen")
                }
                Text("Grafiken: Our World in Data (CC BY), passend zu den Begriffen der Meldung. Klick öffnet die interaktive Grafik.")
                    .font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
            }
        }
    }
}
