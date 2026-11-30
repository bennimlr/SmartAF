import Foundation

/// "Börse & Wirtschaft": a learning path of modules. Every reading is a human-written page from a real source
/// (Wikipedia, central banks, the SEC, investor education sites); SmartAF only picks the order. Nothing is generated.
public enum Markets {
    public static let topicId = "markets"

    public struct Reading: Hashable, Identifiable, Sendable {
        public var title: String
        public var source: String
        public var url: String
        public var minutes: Int
        public var id: String { "lp:\(url)" }
        public var isWikipedia: Bool { url.contains("wikipedia.org/wiki/") }
    }

    /// A term you meet in the news, linked to the module that explains it and to its Wikipedia article
    public struct Term: Hashable, Identifiable, Sendable {
        public var name: String
        /// German Wikipedia title
        public var wiki: String
        public var module: String
        /// Words that mark the term in a headline (German and English). All-caps aliases match case-sensitively.
        public var aliases: [String]
        public var id: String { name }
        public var wikiURL: String { "https://de.wikipedia.org/wiki/" + wiki.replacingOccurrences(of: " ", with: "_") }
    }

    public struct Module: Hashable, Identifiable, Sendable {
        public var id: String
        public var number: Int
        public var title: String
        public var blurb: String
        public var readings: [Reading]
        public var terms: [Term] { Markets.terms.filter { $0.module == id } }
    }

    static func wiki(_ title: String, _ minutes: Int) -> Reading {
        Reading(title: title, source: "Wikipedia", url: "https://de.wikipedia.org/wiki/" + title.replacingOccurrences(of: " ", with: "_"), minutes: minutes)
    }
    static func web(_ title: String, _ source: String, _ url: String, _ minutes: Int) -> Reading {
        Reading(title: title, source: source, url: url, minutes: minutes)
    }

    public static let modules: [Module] = [
        Module(id: "basics", number: 1, title: "Wie die Börse funktioniert",
               blurb: "Aktien, Börsen, Indizes, Orders und ETFs",
               readings: [wiki("Aktie", 15), wiki("Börse", 12), wiki("Aktienindex", 8), wiki("Orderbuch", 6),
                          wiki("Market Maker", 5), wiki("Exchange-traded Fund", 12),
                          web("Getting started", "Bogleheads Wiki", "https://www.bogleheads.org/wiki/Getting_started", 10)]),
        Module(id: "statements", number: 2, title: "Bilanz, GuV und Cashflow lesen",
               blurb: "Was in einem Geschäftsbericht steht und wie die drei Rechenwerke zusammenhängen",
               readings: [wiki("Geschäftsbericht", 6), wiki("Bilanz", 15), wiki("Gewinn- und Verlustrechnung", 12),
                          wiki("Kapitalflussrechnung", 10), wiki("Abschreibung", 10),
                          web("Beginners' Guide to Financial Statements", "U.S. SEC", "https://www.sec.gov/about/reports-publications/beginners-guide-financial-statements", 25)]),
        Module(id: "ratios", number: 3, title: "Kennzahlen verstehen",
               blurb: "KGV, Margen, Free Cashflow, Rendite auf das Kapital, Verschuldung",
               readings: [wiki("Kurs-Gewinn-Verhältnis", 8), wiki("Ergebnis je Aktie", 5), wiki("EBIT", 4), wiki("EBITDA", 5),
                          wiki("Umsatzrendite", 4), wiki("Eigenkapitalrendite", 6), wiki("Free Cashflow", 5),
                          wiki("Verschuldungsgrad", 5), wiki("Dividendenrendite", 4), wiki("Kurs-Buchwert-Verhältnis", 5),
                          web("Price-to-Earnings Ratio", "Investopedia", "https://www.investopedia.com/terms/p/price-earningsratio.asp", 10)]),
        Module(id: "valuation", number: 4, title: "Unternehmen bewerten",
               blurb: "Was eine Firma wert ist: Discounted Cashflow, Multiples, Burggraben, Sicherheitsmarge",
               readings: [wiki("Unternehmensbewertung", 12), wiki("Discounted-Cashflow-Verfahren", 12), wiki("Multiplikatormethode", 6),
                          wiki("Kapitalkosten", 6), wiki("Value Investing", 10),
                          web("Economic Moat", "Investopedia", "https://www.investopedia.com/terms/e/economicmoat.asp", 8),
                          web("Damodaran Online (Valuation)", "Aswath Damodaran, NYU Stern", "https://pages.stern.nyu.edu/~adamodar/", 20),
                          web("Briefe an die Aktionäre", "Berkshire Hathaway (Warren Buffett)", "https://www.berkshirehathaway.com/letters/letters.html", 30)]),
        Module(id: "macro", number: 5, title: "Zinsen, Inflation und Notenbanken",
               blurb: "Warum Leitzinsen, Inflation und Konjunktur die Kurse bewegen",
               readings: [wiki("Inflation", 15), wiki("Leitzins", 6), wiki("Europäische Zentralbank", 12),
                          wiki("Federal Reserve System", 12), wiki("Konjunktur", 8), wiki("Bruttoinlandsprodukt", 10),
                          wiki("Quantitative Lockerung", 8),
                          web("Was ist Inflation?", "Europäische Zentralbank", "https://www.ecb.europa.eu/ecb-and-you/explainers/tell-me-more/html/what_is_inflation.de.html", 6),
                          web("Erklärt: Geldpolitik", "Europäische Zentralbank", "https://www.ecb.europa.eu/ecb-and-you/explainers/html/index.de.html", 10)]),
        Module(id: "assets", number: 6, title: "Anleihen, Rohstoffe, Währungen, Derivate",
               blurb: "Die anderen Märkte neben Aktien und wie sie zusammenhängen",
               readings: [wiki("Anleihe", 12), wiki("Rendite", 6), wiki("Zinsstrukturkurve", 8), wiki("Rating", 8),
                          wiki("Rohstoff", 6), wiki("Wechselkurs", 8), wiki("Derivat (Wirtschaft)", 10),
                          wiki("Option (Wirtschaft)", 10), wiki("Terminkontrakt", 6)]),
        Module(id: "risk", number: 7, title: "Risiko, Streuung und Psychologie",
               blurb: "Warum Streuen hilft und welche Denkfehler Anleger Geld kosten",
               readings: [wiki("Diversifikation (Wirtschaft)", 6), wiki("Portfoliotheorie", 10), wiki("Volatilität", 6),
                          wiki("Effizienzmarkthypothese", 10), wiki("Behavioral Finance", 10), wiki("Verlustaversion", 5),
                          wiki("Spekulationsblase", 10),
                          web("Bogleheads investment philosophy", "Bogleheads Wiki", "https://www.bogleheads.org/wiki/Bogleheads%C2%AE_investment_philosophy", 10)]),
        Module(id: "practice", number: 8, title: "Praxis in Österreich",
               blurb: "Depot, Broker, Sparplan und Steuern (KESt)",
               readings: [wiki("Depot (Bank)", 5), wiki("Sparplan", 5), wiki("Thesaurierung", 4),
                          wiki("Kapitalertragsteuer (Österreich)", 8),
                          web("Kapitalertragsteuer", "oesterreich.gv.at", "https://www.oesterreich.gv.at/themen/steuern_und_finanzen/sonstige_steuern/Seite.3320100.html", 6)]),
    ]

    public static let terms: [Term] = [
        // 1 Grundlagen
        Term(name: "Aktienindex", wiki: "Aktienindex", module: "basics", aliases: ["DAX", "ATX", "S&P 500", "Nasdaq", "Dow Jones", "Euro Stoxx", "Nikkei", "MSCI World", "Leitindex", "stock index"]),
        Term(name: "Dividende", wiki: "Dividende", module: "basics", aliases: ["Dividende", "dividend", "Ausschüttung"]),
        Term(name: "ETF", wiki: "Exchange-traded Fund", module: "basics", aliases: ["ETF", "ETFs", "Indexfonds", "index fund"]),
        Term(name: "Börsengang", wiki: "Börsengang", module: "basics", aliases: ["Börsengang", "IPO", "IPOs", "goes public"]),
        Term(name: "Marktkapitalisierung", wiki: "Marktkapitalisierung", module: "basics", aliases: ["Marktkapitalisierung", "Börsenwert", "market cap", "market value"]),
        Term(name: "Leerverkauf", wiki: "Leerverkauf", module: "basics", aliases: ["Leerverkauf", "Leerverkäufer", "short seller", "short selling", "short squeeze"]),
        // 2 Geschäftsberichte
        Term(name: "Quartalszahlen", wiki: "Quartalsbericht", module: "statements", aliases: ["Quartalszahlen", "Quartalsbericht", "Quartalsergebnis", "earnings", "quarterly results", "Jahreszahlen"]),
        Term(name: "Umsatz", wiki: "Umsatzerlös", module: "statements", aliases: ["Umsatz", "Umsätze", "revenue", "sales"]),
        Term(name: "Abschreibung", wiki: "Abschreibung", module: "statements", aliases: ["Abschreibung", "Abschreibungen", "write-down", "impairment"]),
        Term(name: "Prognose", wiki: "Prognose", module: "statements", aliases: ["Prognose", "Ausblick", "guidance", "outlook", "Gewinnwarnung", "profit warning"]),
        // 3 Kennzahlen
        Term(name: "KGV", wiki: "Kurs-Gewinn-Verhältnis", module: "ratios", aliases: ["KGV", "P/E", "price-to-earnings"]),
        Term(name: "Marge", wiki: "Umsatzrendite", module: "ratios", aliases: ["Marge", "Margen", "margin", "margins"]),
        Term(name: "Free Cashflow", wiki: "Free Cashflow", module: "ratios", aliases: ["Free Cashflow", "free cash flow", "Cashflow", "cash flow"]),
        Term(name: "Verschuldung", wiki: "Verschuldungsgrad", module: "ratios", aliases: ["Verschuldung", "Schulden", "debt", "leverage"]),
        // 4 Bewertung
        Term(name: "Übernahme", wiki: "Unternehmensübernahme", module: "valuation", aliases: ["Übernahme", "Übernahmeangebot", "Fusion", "takeover", "acquisition", "acquire", "merger", "buyout"]),
        Term(name: "Aktienrückkauf", wiki: "Aktienrückkauf", module: "valuation", aliases: ["Aktienrückkauf", "Rückkauf", "buyback", "buybacks", "share repurchase"]),
        Term(name: "Bewertung", wiki: "Unternehmensbewertung", module: "valuation", aliases: ["valuation", "Unternehmenswert", "Firmenwert"]),
        // 5 Makro
        Term(name: "Leitzins", wiki: "Leitzins", module: "macro", aliases: ["Leitzins", "Zinssenkung", "Zinserhöhung", "Zinsentscheid", "Zinspause", "interest rate", "rate cut", "rate hike", "rates"]),
        Term(name: "Inflation", wiki: "Inflation", module: "macro", aliases: ["Inflation", "Teuerung", "Verbraucherpreise", "CPI", "PCE", "prices"]),
        Term(name: "EZB", wiki: "Europäische Zentralbank", module: "macro", aliases: ["EZB", "ECB", "Lagarde"]),
        Term(name: "Fed", wiki: "Federal Reserve System", module: "macro", aliases: ["Fed", "Federal Reserve", "Powell", "FOMC"]),
        Term(name: "Konjunktur", wiki: "Konjunktur", module: "macro", aliases: ["Konjunktur", "Rezession", "Wachstum", "recession", "economy", "economic growth", "slowdown"]),
        Term(name: "BIP", wiki: "Bruttoinlandsprodukt", module: "macro", aliases: ["BIP", "GDP", "Wirtschaftsleistung"]),
        Term(name: "Arbeitsmarkt", wiki: "Arbeitsmarkt", module: "macro", aliases: ["Arbeitsmarkt", "Arbeitslosigkeit", "Arbeitslosenquote", "jobs report", "payrolls", "unemployment"]),
        Term(name: "Zölle", wiki: "Zoll (Abgabe)", module: "macro", aliases: ["Zoll", "Zölle", "tariff", "tariffs", "Handelskrieg", "trade war"]),
        // 6 Andere Märkte
        Term(name: "Anleihe", wiki: "Anleihe", module: "assets", aliases: ["Anleihe", "Anleihen", "Staatsanleihe", "Staatsanleihen", "bond", "bonds", "Treasury", "Treasuries", "yield", "yields", "Rendite"]),
        Term(name: "Rating", wiki: "Rating", module: "assets", aliases: ["Rating", "Moody's", "S&P Global", "Fitch", "downgrade", "Herabstufung"]),
        Term(name: "Ölpreis", wiki: "Ölpreis", module: "assets", aliases: ["Ölpreis", "Öl", "Brent", "WTI", "oil", "crude", "OPEC"]),
        Term(name: "Gold", wiki: "Gold als Kapitalanlage", module: "assets", aliases: ["Gold", "Goldpreis", "gold price"]),
        Term(name: "Wechselkurs", wiki: "Wechselkurs", module: "assets", aliases: ["Wechselkurs", "Devisen", "Dollarkurs", "Euro-Kurs", "Yen", "currency", "currencies", "forex"]),
        Term(name: "Kryptowährung", wiki: "Kryptowährung", module: "assets", aliases: ["Bitcoin", "Krypto", "Kryptowährung", "crypto", "Ethereum", "stablecoin"]),
        Term(name: "Derivat", wiki: "Derivat (Wirtschaft)", module: "assets", aliases: ["Derivat", "Derivate", "Futures", "derivatives"]),
        // 7 Risiko
        Term(name: "Volatilität", wiki: "Volatilität", module: "risk", aliases: ["Volatilität", "volatility", "VIX", "Kurssturz", "Ausverkauf", "sell-off", "selloff", "crash", "Rally", "rally"]),
        Term(name: "Blase", wiki: "Spekulationsblase", module: "risk", aliases: ["Blase", "Spekulationsblase", "bubble"]),
        // 8 Praxis
        Term(name: "KESt", wiki: "Kapitalertragsteuer (Österreich)", module: "practice", aliases: ["KESt", "Kapitalertragsteuer", "capital gains tax"]),
    ]

    public static func module(_ id: String) -> Module? { modules.first { $0.id == id } }

    public static var allReadings: [Reading] { modules.flatMap(\.readings) }

    /// Terms that occur in a text as whole words. All-caps aliases (KGV, ECB, Fed, …) must match exactly,
    /// others ignore case. Each term at most once, in the order of `terms`.
    public static func terms(in text: String, limit: Int = 3) -> [Term] {
        guard !text.isEmpty else { return [] }
        var out: [Term] = []
        for t in terms where out.count < limit {
            if t.aliases.contains(where: { matches($0, in: text) }) { out.append(t) }
        }
        return out
    }

    static func matches(_ alias: String, in text: String) -> Bool {
        let letters = alias.filter(\.isLetter)
        let caseSensitive = letters.count <= 5 && letters == letters.uppercased() || alias == "Fed"
        let escaped = NSRegularExpression.escapedPattern(for: alias)
        let pattern = "(?<![\\p{L}\\p{N}])\(escaped)(?![\\p{L}\\p{N}])"
        var options: String.CompareOptions = [.regularExpression]
        if !caseSensitive { options.insert(.caseInsensitive) }
        return text.range(of: pattern, options: options) != nil
    }

    public struct PathProgress: Equatable, Sendable {
        public var done: Int
        public var total: Int
        /// First module that is not finished, and its first reading not done yet
        public var nextModule: String?
        public var nextReading: Reading?
    }

    /// `isDone` tells whether a reading (by id) is learned
    public static func progress(isDone: (String) -> Bool) -> PathProgress {
        let all = allReadings
        let done = all.filter { isDone($0.id) }.count
        for m in modules {
            if let r = m.readings.first(where: { !isDone($0.id) }) {
                return PathProgress(done: done, total: all.count, nextModule: m.id, nextReading: r)
            }
        }
        return PathProgress(done: done, total: all.count, nextModule: nil, nextReading: nil)
    }

    /// "Titel - Reuters" (Google News) → "Titel"
    public static func cleanTitle(_ title: String) -> String {
        for suffix in [" - Reuters", " – Reuters", " | Reuters"] where title.hasSuffix(suffix) { return String(title.dropLast(suffix.count)) }
        return title
    }
}
