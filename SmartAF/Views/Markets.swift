import SwiftUI

/// Börsen-Kacheln im Monitor: Kurs, Veränderung zum Vortag und Mini-Verlauf (5 Tage).
/// Reine Kursdaten von Yahoo Finance (verzögert), keine Einschätzungen.
struct MarketQuote: Identifiable, Equatable {
    let id: String
    let name: String
    let price: Double
    let previousClose: Double
    /// Verlauf der letzten Tage (ohne Lücken)
    let closes: [Double]
    let currency: String?

    var change: Double { previousClose == 0 ? 0 : (price - previousClose) / previousClose * 100 }
}

enum Markets {
    struct Item: Codable, Hashable { let symbol: String; let name: String; let kind: String }
    struct Config: Codable { let source: String; let sourceURL: String; let items: [Item] }

    static let config: Config = {
        guard let url = Bundle.main.url(forResource: "markets", withExtension: "json", subdirectory: "data"),
              let data = try? Data(contentsOf: url),
              let c = try? JSONDecoder().decode(Config.self, from: data) else {
            return Config(source: "Yahoo Finance", sourceURL: "https://finance.yahoo.com/markets/", items: [])
        }
        return c
    }()

    static func chartURL(_ symbol: String) -> URL? {
        var c = URLComponents(string: "https://query1.finance.yahoo.com/v8/finance/chart/")!
        c.percentEncodedPath += symbol.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(.init(charactersIn: "-."))) ?? symbol
        c.queryItems = [.init(name: "range", value: "5d"), .init(name: "interval", value: "1h")]
        return c.url
    }

    static func pageURL(_ symbol: String) -> URL? {
        URL(string: "https://finance.yahoo.com/quote/" + (symbol.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(.init(charactersIn: "-."))) ?? symbol))
    }

    /// Liest die Antwort der Yahoo-Chart-Schnittstelle
    static func parse(_ data: Data, item: Item) -> MarketQuote? {
        struct Response: Decodable {
            struct Chart: Decodable { let result: [Result]? }
            struct Result: Decodable {
                struct Meta: Decodable { let regularMarketPrice: Double?; let chartPreviousClose: Double?; let currency: String?; let gmtoffset: Int? }
                struct Indicators: Decodable { struct Quote: Decodable { let close: [Double?]? }; let quote: [Quote]? }
                let meta: Meta
                let timestamp: [Double]?
                let indicators: Indicators?
            }
            let chart: Chart
        }
        guard let r = try? JSONDecoder().decode(Response.self, from: data).chart.result?.first else { return nil }
        let raw = r.indicators?.quote?.first?.close ?? []
        let times = r.timestamp ?? []
        // Paare aus Zeit und Kurs, Lücken (null) fallen weg
        let points = zip(times, raw).compactMap { t, c in c.map { (t, $0) } }
        let closes = points.isEmpty ? raw.compactMap { $0 } : points.map(\.1)
        guard let price = r.meta.regularMarketPrice ?? closes.last else { return nil }
        // Vortag: letzter Kurs vor dem Handelstag des jüngsten Kurses (Börsenzeit). chartPreviousClose wäre der Stand vor 5 Tagen.
        let offset = Double(r.meta.gmtoffset ?? 0)
        func day(_ t: Double) -> Int { Int(((t + offset) / 86400).rounded(.down)) }
        var prev = r.meta.chartPreviousClose ?? closes.first ?? price
        if let last = points.last, let before = points.last(where: { day($0.0) < day(last.0) }) { prev = before.1 }
        return MarketQuote(id: item.symbol, name: item.name, price: price, previousClose: prev, closes: closes, currency: r.meta.currency)
    }
}

@MainActor @Observable final class MarketStore {
    static let shared = MarketStore()
    private(set) var quotes: [MarketQuote] = []
    private(set) var updated: Date?
    private(set) var failed = false

    func refreshIfNeeded() async {
        if let updated, Date.now.timeIntervalSince(updated) < 300 { return }
        await refresh()
    }

    func refresh() async {
        let items = Markets.config.items
        let results = await withTaskGroup(of: (Int, MarketQuote?).self) { group in
            for (i, item) in items.enumerated() {
                group.addTask {
                    guard let url = Markets.chartURL(item.symbol) else { return (i, nil) }
                    var req = URLRequest(url: url, timeoutInterval: 12)
                    req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 15_0) SmartAF/1.0", forHTTPHeaderField: "User-Agent")
                    guard let (data, _) = try? await URLSession.shared.data(for: req) else { return (i, nil) }
                    return (i, Markets.parse(data, item: item))
                }
            }
            var out: [(Int, MarketQuote?)] = []
            for await r in group { out.append(r) }
            return out
        }
        let list = results.sorted { $0.0 < $1.0 }.compactMap(\.1)
        failed = list.isEmpty
        if !list.isEmpty { quotes = list; updated = .now }
    }
}

/// Kachel mit Name, Kurs, Prozent und Mini-Verlauf
struct MarketTile: View {
    let quote: MarketQuote
    @Environment(AppModel.self) private var model

    var body: some View {
        let up = quote.change >= 0
        let color = up ? Color(red: 0.2, green: 0.62, blue: 0.4) : Color(red: 0.85, green: 0.33, blue: 0.28)
        Button {
            if let u = Markets.pageURL(quote.id) { model.read(ReaderTarget(url: u, title: quote.name, source: "Yahoo Finance")) }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(quote.name).font(Theme.sans(11.5, weight: .semibold)).lineLimit(1)
                HStack(alignment: .firstTextBaseline) {
                    Text(Self.format(quote.price)).font(Theme.mono(12))
                    Spacer(minLength: 2)
                    Text(String(format: "%@%.2f %%", up ? "+" : "−", abs(quote.change))).font(Theme.mono(10.5, weight: .semibold)).foregroundStyle(color)
                }
                Sparkline(values: quote.closes, color: color).frame(height: 24)
            }
            .padding(9)
            .background(Theme.bg, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("\(quote.name): Veränderung zum letzten Schlusskurs, Verlauf 5 Tage. Quelle: Yahoo Finance (verzögert)")
    }

    static func format(_ v: Double) -> String {
        v.formatted(.number.precision(.fractionLength(v < 10 ? 4 : 2)).locale(.de))
    }
}

struct Sparkline: View {
    let values: [Double]
    let color: Color

    var body: some View {
        GeometryReader { g in
            if let lo = values.min(), let hi = values.max(), values.count > 1 {
                let span = max(hi - lo, .ulpOfOne)
                Path { p in
                    for (i, v) in values.enumerated() {
                        let pt = CGPoint(x: g.size.width * Double(i) / Double(values.count - 1),
                                         y: g.size.height * (1 - (v - lo) / span))
                        i == 0 ? p.move(to: pt) : p.addLine(to: pt)
                    }
                }
                .stroke(color, style: StrokeStyle(lineWidth: 1.4, lineJoin: .round))
            }
        }
    }
}

/// Abschnitt „Märkte“ in der Monitor-Seitenleiste
struct MarketSection: View {
    @State private var store = MarketStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Kicker(text: "Märkte", color: Theme.accent).usageSection("Märkte")
                Spacer()
                if let u = store.updated { Text(u.hm).font(Theme.mono(10.5)).foregroundStyle(Theme.faint) }
            }
            if store.quotes.isEmpty {
                Text(store.failed ? "Kurse konnten nicht geladen werden." : "Kurse werden geladen …").font(Theme.sans(12)).foregroundStyle(Theme.mute)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(store.quotes) { MarketTile(quote: $0) }
            }
            Text("Quelle: \(Markets.config.source)").font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
        }
        .task { await store.refreshIfNeeded() }
    }
}
