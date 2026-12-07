import SwiftUI

/// Kennzahlen pro Land: Weltbank (Bevölkerung, BIP, Lebenserwartung) und IWF World Economic Outlook
/// (Inflation, Wachstum, Arbeitslosigkeit, Staatsschulden). Nur Zahlen mit Jahr und Quelle, keine Bewertung.
struct CountryFact: Identifiable, Hashable, Codable {
    enum Unit: String, Codable { case people, usd, percent, years }
    let id: String          // Kennzahl, z. B. SP.POP.TOTL
    let label: String
    let value: Double
    let year: Int
    let unit: Unit
    let source: String      // „Weltbank“ oder „IWF“
    /// IWF-Werte für das laufende Jahr sind Schätzungen
    let estimate: Bool

    var text: String { CountryFacts.format(value, unit) }
}

enum CountryFacts {
    struct Indicator: Hashable { let id: String; let label: String; let unit: CountryFact.Unit }

    static let worldBank: [Indicator] = [
        .init(id: "SP.POP.TOTL", label: "Bevölkerung", unit: .people),
        .init(id: "NY.GDP.MKTP.CD", label: "Wirtschaftsleistung (BIP)", unit: .usd),
        .init(id: "NY.GDP.PCAP.CD", label: "BIP pro Kopf", unit: .usd),
        .init(id: "SP.DYN.LE00.IN", label: "Lebenserwartung", unit: .years),
    ]
    static let imf: [Indicator] = [
        .init(id: "PCPIPCH", label: "Inflation", unit: .percent),
        .init(id: "NGDP_RPCH", label: "Wirtschaftswachstum", unit: .percent),
        .init(id: "LUR", label: "Arbeitslosenquote", unit: .percent),
        .init(id: "GGXWDG_NGDP", label: "Staatsschulden zum BIP", unit: .percent),
    ]

    static func worldBankURL(_ id: String) -> URL {
        URL(string: "https://api.worldbank.org/v2/country/all/indicator/\(id)?format=json&mrnev=1&per_page=500")!
    }
    static func imfURL(_ id: String) -> URL { URL(string: "https://www.imf.org/external/datamapper/api/v1/\(id)")! }
    static func worldBankPage(_ iso2: String) -> URL { URL(string: "https://data.worldbank.org/country/\(iso2.lowercased())")! }
    static func imfPage(_ iso3: String) -> URL { URL(string: "https://www.imf.org/external/datamapper/profile/\(iso3)")! }

    /// Weltbank: jüngster vorhandener Wert je Land (ISO2) und dabei die ISO3-Codes für den IWF
    static func parseWorldBank(_ data: Data) -> (values: [String: (Double, Int)], iso3: [String: String]) {
        guard let arr = try? JSONSerialization.jsonObject(with: data) as? [Any], arr.count > 1,
              let rows = arr[1] as? [[String: Any]] else { return ([:], [:]) }
        var values: [String: (Double, Int)] = [:]
        var iso3: [String: String] = [:]
        for r in rows {
            // Nur Länder: Regionen und Gruppen haben Ziffern im Code (1W = Welt, 4E = Ostasien)
            guard let c = r["country"] as? [String: Any], let id = c["id"] as? String, id.count == 2, id.allSatisfy(\.isLetter) else { continue }
            if let i3 = r["countryiso3code"] as? String, i3.count == 3 { iso3[id] = i3 }
            guard let v = (r["value"] as? NSNumber)?.doubleValue, let y = Int(r["date"] as? String ?? "") else { continue }
            values[id] = (v, y)
        }
        return (values, iso3)
    }

    /// IWF: Werte je Land (ISO3) und Jahr. Genommen wird das laufende Jahr (Schätzung) oder das letzte davor.
    static func parseIMF(_ data: Data, indicator: String, year: Int) -> [String: (Double, Int)] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let values = root["values"] as? [String: Any],
              let byCountry = values[indicator] as? [String: [String: Any]] else { return [:] }
        var out: [String: (Double, Int)] = [:]
        for (iso3, years) in byCountry {
            let pairs = years.compactMap { k, v -> (Int, Double)? in
                guard let y = Int(k), y <= year, let d = (v as? NSNumber)?.doubleValue else { return nil }
                return (y, d)
            }
            if let best = pairs.max(by: { $0.0 < $1.0 }) { out[iso3] = (best.1, best.0) }
        }
        return out
    }

    static func format(_ v: Double, _ unit: CountryFact.Unit) -> String {
        let de = Locale(identifier: "de_AT")
        func num(_ x: Double, _ digits: Int) -> String { x.formatted(.number.precision(.fractionLength(digits)).locale(de)) }
        switch unit {
        case .percent: return num(v, 1) + " %"
        case .years: return num(v, 1) + " Jahre"
        case .people:
            if v >= 1e9 { return num(v / 1e9, 2) + " Mrd." }
            if v >= 1e6 { return num(v / 1e6, 1) + " Mio." }
            return num(v, 0)
        case .usd:
            if v >= 1e12 { return num(v / 1e12, 2) + " Bio. $" }
            if v >= 1e9 { return num(v / 1e9, 0) + " Mrd. $" }
            if v >= 1e6 { return num(v / 1e6, 0) + " Mio. $" }
            return num(v, 0) + " $"
        }
    }
}

@MainActor @Observable
final class CountryFactsStore {
    static let shared = CountryFactsStore()

    struct Snapshot: Codable {
        var saved: Date
        var facts: [String: [CountryFact]]   // ISO2 → Kennzahlen
        var iso3: [String: String]
    }

    private(set) var snapshot: Snapshot?
    private(set) var loading = false
    private var url: URL? {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return nil }
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("SmartAF", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("kennzahlen.json")
    }

    init() {
        if let url, let data = try? Data(contentsOf: url) {
            let dec = JSONDecoder(); dec.dateDecodingStrategy = .secondsSince1970
            snapshot = try? dec.decode(Snapshot.self, from: data)
        }
    }

    func facts(_ iso2: String) -> [CountryFact] { snapshot?.facts[iso2] ?? [] }
    func iso3(_ iso2: String) -> String? { snapshot?.iso3[iso2] }

    /// Einmal pro Woche neu laden; die Zahlen ändern sich selten
    func loadIfNeeded() async {
        if let s = snapshot, Date.now.timeIntervalSince(s.saved) < 7 * 86400, !s.facts.isEmpty { return }
        guard !loading else { return }
        loading = true
        defer { loading = false }
        let year = Calendar(identifier: .gregorian).component(.year, from: .now)

        var facts: [String: [CountryFact]] = [:]
        var iso3: [String: String] = [:]
        for ind in CountryFacts.worldBank {
            guard let data = await Self.get(CountryFacts.worldBankURL(ind.id)) else { continue }
            let (values, map) = CountryFacts.parseWorldBank(data)
            iso3.merge(map) { a, _ in a }
            for (c, (v, y)) in values {
                facts[c, default: []].append(CountryFact(id: ind.id, label: ind.label, value: v, year: y, unit: ind.unit, source: "Weltbank", estimate: false))
            }
        }
        let iso2 = Dictionary(iso3.map { ($0.value, $0.key) }, uniquingKeysWith: { a, _ in a })
        for ind in CountryFacts.imf {
            guard let data = await Self.get(CountryFacts.imfURL(ind.id)) else { continue }
            for (c3, (v, y)) in CountryFacts.parseIMF(data, indicator: ind.id, year: year) {
                guard let c = iso2[c3] else { continue }
                facts[c, default: []].append(CountryFact(id: ind.id, label: ind.label, value: v, year: y, unit: ind.unit, source: "IWF", estimate: y >= year))
            }
        }
        guard !facts.isEmpty else { return }
        let snap = Snapshot(saved: .now, facts: facts, iso3: iso3)
        snapshot = snap
        if let url {
            let enc = JSONEncoder(); enc.dateEncodingStrategy = .secondsSince1970
            try? enc.encode(snap).write(to: url, options: .atomic)
        }
    }

    private static func get(_ url: URL) async -> Data? {
        var req = URLRequest(url: url, timeoutInterval: 30)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }
}

/// Kacheln mit den Kennzahlen eines Landes (Monitor → Land)
struct CountryFactsCard: View {
    let iso2: String
    let name: String
    @Environment(AppModel.self) private var model
    @State private var store = CountryFactsStore.shared

    var body: some View {
        let facts = order(store.facts(iso2))
        VStack(alignment: .leading, spacing: 8) {
            Kicker(text: "Kennzahlen").usageSection("Kennzahlen")
            if facts.isEmpty {
                Text(store.loading ? "Lädt Zahlen von Weltbank und IWF …" : "Keine Zahlen verfügbar")
                    .font(Theme.sans(12)).foregroundStyle(Theme.faint)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(facts) { f in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.label).font(Theme.sans(10.5)).foregroundStyle(Theme.mute).lineLimit(1)
                            Text(f.text).font(Theme.serif(17, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                            Text("\(String(f.year))\(f.estimate ? " · Schätzung" : "") · \(f.source)")
                                .font(Theme.mono(9.5)).foregroundStyle(Theme.faint)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(Theme.raise, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
                    }
                }
                HStack(spacing: 10) {
                    Button("Weltbank-Daten") { model.read(ReaderTarget(url: CountryFacts.worldBankPage(iso2), title: "Weltbank: \(name)", source: "Weltbank")) }
                    if let i3 = store.iso3(iso2) {
                        Button("IWF-Länderprofil") { model.read(ReaderTarget(url: CountryFacts.imfPage(i3), title: "IWF: \(name)", source: "IWF")) }
                    }
                }
                .buttonStyle(.plain).font(Theme.sans(11.5, weight: .semibold)).foregroundStyle(Theme.accent)
            }
        }
        .task { await store.loadIfNeeded() }
        .accessibilityIdentifier("kennzahlen")
    }

    private func order(_ list: [CountryFact]) -> [CountryFact] {
        let ids = (CountryFacts.worldBank + CountryFacts.imf).map(\.id)
        return list.sorted { (ids.firstIndex(of: $0.id) ?? 99) < (ids.firstIndex(of: $1.id) ?? 99) }
    }
}
