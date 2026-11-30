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
        /// Where a tap on the term leads: a specialist lexicon if known, else Wikipedia
        public var lookupURL: String { Markets.lexicon[name] ?? wikiURL }
        public var lookupSource: String { Markets.lexicon[name] == nil ? "Wikipedia" : "Wiener Börse" }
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

    // Sources: central banks (EZB, Bundesbank, Fed), IWF, Börsen (Wiener Börse, Deutsche Börse), US-Börsenaufsicht (SEC /
    // investor.gov), Universitäten (MIT, Yale, NYU Stern), bpb, BMF, WKO, FMA, Investoren-Primärtexte (Buffett, Marks).
    // Wikipedia only as a supplement at the end of a module. All links checked 2026-11-30.
    public static let modules: [Module] = [
        Module(id: "basics", number: 1, title: "Wie die Börse funktioniert",
               blurb: "Aktien, Börsen, Indizes, Orders und ETFs",
               readings: [web("Einmaleins der Wiener Börse und Börsebegriffe", "Wiener Börse", "https://www.wienerborse.at/uploads/u/cms/files/wissen/publikationen/einmaleins-der-wiener-boerse-und-boersebegriffe.pdf", 30),
                          web("Aktie", "Wiener Börse – Börsenlexikon", "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-a/aktie/", 5),
                          web("Learn About Investment Options", "SEC / investor.gov", "https://www.investor.gov/introduction-investing/investing-basics/save-and-invest/learn-about-investment-options", 15),
                          web("Mutual Funds and ETFs – A Guide for Investors", "SEC / investor.gov", "https://www.investor.gov/introduction-investing/investing-basics/glossary/mutual-funds-and-exchange-traded-funds-etfs-guide-investors", 25),
                          web("Financial Markets, Vorlesung 1 (Video)", "Yale, Robert Shiller", "https://oyc.yale.edu/economics/econ-252-11/lecture-1", 70),
                          web("Börse von A bis Z", "Deutsche Börse", "https://live.deutsche-boerse.com/boerseaz", 15),
                          wiki("Aktie", 15)]),
        Module(id: "statements", number: 2, title: "Bilanz, GuV und Cashflow lesen",
               blurb: "Was in einem Geschäftsbericht steht und wie die drei Rechenwerke zusammenhängen",
               readings: [web("Beginners' Guide to Financial Statements", "SEC / investor.gov", "https://www.investor.gov/introduction-investing/investing-basics/glossary/beginners-guide-financial-statements", 25),
                          web("How do I look up a company's financial statements?", "SEC / investor.gov", "https://www.investor.gov/introduction-investing/investing-basics/glossary/how-do-i-look-companys-financial-statements", 5),
                          web("A Primer on Financial Statements", "Aswath Damodaran, NYU Stern", "https://pages.stern.nyu.edu/~adamodar/New_Home_Page/AccPrimer/accstate.htm", 30),
                          web("Bilanz", "Wiener Börse – Börsenlexikon", "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-b/bilanz/", 3),
                          web("Cashflow", "Wiener Börse – Börsenlexikon", "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-c/cashflow/", 3),
                          wiki("Kapitalflussrechnung", 10)]),
        Module(id: "ratios", number: 3, title: "Kennzahlen verstehen",
               blurb: "KGV, Margen, Free Cashflow, Rendite auf das Kapital, Verschuldung",
               readings: [web("Kurs-Gewinn-Verhältnis", "bpb – Lexikon der Wirtschaft", "https://www.bpb.de/kurz-knapp/lexika/lexikon-der-wirtschaft/19874/kurs-gewinn-verhaeltnis/", 3),
                          web("Was sagt das KGV aus?", "Wiener Börse – Börsenlexikon", "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-k/kurs-gewinn-verhaeltnis/", 4),
                          web("Price-to-Earnings Ratio", "Investopedia", "https://www.investopedia.com/terms/p/price-earningsratio.asp", 10),
                          web("Operating Margin", "Investopedia", "https://www.investopedia.com/terms/o/operatingmargin.asp", 8),
                          web("Free Cash Flow", "Investopedia", "https://www.investopedia.com/terms/f/freecashflow.asp", 10),
                          web("Return on Equity", "Investopedia", "https://www.investopedia.com/terms/r/returnonequity.asp", 8),
                          web("Return on Invested Capital", "Investopedia", "https://www.investopedia.com/terms/r/returnoninvestmentcapital.asp", 8),
                          web("Debt-to-Equity Ratio", "Investopedia", "https://www.investopedia.com/terms/d/debtequityratio.asp", 8),
                          web("Gewinn je Aktie", "Wiener Börse – Börsenlexikon", "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-g/gewinn-je-aktie/", 3)]),
        Module(id: "valuation", number: 4, title: "Unternehmen bewerten",
               blurb: "Was eine Firma wert ist: Barwert, Discounted Cashflow, Multiples, Burggraben",
               readings: [web("Present Value Relations (Video)", "MIT, Andrew Lo", "https://ocw.mit.edu/courses/15-401-finance-theory-i-fall-2008/pages/video-lectures-and-slides/present-value-relations/", 80),
                          web("Equities (Video)", "MIT, Andrew Lo", "https://ocw.mit.edu/courses/15-401-finance-theory-i-fall-2008/pages/video-lectures-and-slides/equities/", 80),
                          web("Discounted Cash Flow", "Investopedia", "https://www.investopedia.com/terms/d/dcf.asp", 10),
                          web("Economic Moat", "Investopedia", "https://www.investopedia.com/terms/e/economicmoat.asp", 8),
                          web("Online-Kurs Bewertung (Videos)", "Aswath Damodaran, NYU Stern", "https://pages.stern.nyu.edu/~adamodar/New_Home_Page/webcastvalonline.htm", 60),
                          web("Owner's Manual", "Berkshire Hathaway (Warren Buffett)", "https://www.berkshirehathaway.com/ownman.pdf", 30),
                          web("Briefe an die Aktionäre", "Berkshire Hathaway (Warren Buffett)", "https://www.berkshirehathaway.com/letters/letters.html", 30),
                          web("Memos", "Howard Marks, Oaktree Capital", "https://www.oaktreecapital.com/insights/memos", 30)]),
        Module(id: "macro", number: 5, title: "Zinsen, Inflation und Notenbanken",
               blurb: "Warum Leitzinsen, Inflation und Konjunktur die Kurse bewegen",
               readings: [web("Was ist Geldpolitik?", "Europäische Zentralbank", "https://www.ecb.europa.eu/ecb-and-you/explainers/tell-me/html/what-is-monetary-policy.de.html", 5),
                          web("Was ist Inflation?", "Europäische Zentralbank", "https://www.ecb.europa.eu/ecb-and-you/explainers/tell-me-more/html/what_is_inflation.de.html", 6),
                          web("Inflation: Prices on the Rise", "IWF – Back to Basics", "https://www.imf.org/en/publications/fandd/issues/series/back-to-basics/inflation", 10),
                          web("Geld und Geldpolitik (Buch, online)", "Deutsche Bundesbank", "https://www.bundesbank.de/de/service/schule-und-bildung/unterrichtsmaterialien/sekundarstufe-ii/geld-und-geldpolitik-online-901282", 120),
                          web("The Fed Explained", "Federal Reserve", "https://www.federalreserve.gov/aboutthefed/the-fed-explained.htm", 60),
                          web("Alle Erklärungen der EZB", "Europäische Zentralbank", "https://www.ecb.europa.eu/ecb-and-you/explainers/html/index.de.html", 10)]),
        Module(id: "assets", number: 6, title: "Anleihen, Rohstoffe, Währungen, Derivate",
               blurb: "Die anderen Märkte neben Aktien und wie sie zusammenhängen",
               readings: [web("Bonds and Yields", "IWF – Back to Basics", "https://www.imf.org/en/publications/fandd/issues/2025/03/back-to-basics-bonds-and-yields-s-ali-abbas", 10),
                          web("Bonds", "SEC / investor.gov", "https://www.investor.gov/introduction-investing/investing-basics/investment-products/bonds-or-fixed-income-products/bonds", 10),
                          web("Anleihe", "Wiener Börse – Börsenlexikon", "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-a/anleihe/", 3),
                          web("Fixed-Income Securities (Video)", "MIT, Andrew Lo", "https://ocw.mit.edu/courses/15-401-finance-theory-i-fall-2008/pages/video-lectures-and-slides/fixed-income-securities/", 80),
                          web("Options (Video)", "MIT, Andrew Lo", "https://ocw.mit.edu/courses/15-401-finance-theory-i-fall-2008/pages/video-lectures-and-slides/options/", 80),
                          web("Forward and Futures Contracts (Video)", "MIT, Andrew Lo", "https://ocw.mit.edu/courses/15-401-finance-theory-i-fall-2008/pages/video-lectures-and-slides/forward-and-futures-contracts/", 80),
                          web("Derivate", "Wiener Börse – Börsenlexikon", "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-d/derivate/", 3),
                          wiki("Zinsstrukturkurve", 8)]),
        Module(id: "risk", number: 7, title: "Risiko, Streuung und Psychologie",
               blurb: "Warum Streuen hilft und welche Denkfehler Anleger Geld kosten",
               readings: [web("Risk and Return (Video)", "MIT, Andrew Lo", "https://ocw.mit.edu/courses/15-401-finance-theory-i-fall-2008/pages/video-lectures-and-slides/risk-and-return/", 80),
                          web("Portfolio Theory (Video)", "MIT, Andrew Lo", "https://ocw.mit.edu/courses/15-401-finance-theory-i-fall-2008/pages/video-lectures-and-slides/portfolio-theory/", 80),
                          web("Efficient Markets (Video)", "MIT, Andrew Lo", "https://ocw.mit.edu/courses/15-401-finance-theory-i-fall-2008/pages/video-lectures-and-slides/efficient-markets/", 80),
                          web("Risk Revisited", "Howard Marks, Oaktree Capital", "https://www.oaktreecapital.com/docs/default-source/memos/2014-09-03-risk-revisited.pdf", 30),
                          web("Bogleheads investment philosophy", "Bogleheads Wiki", "https://www.bogleheads.org/wiki/Bogleheads%C2%AE_investment_philosophy", 10),
                          web("Volatilität", "Wiener Börse – Börsenlexikon", "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-v/volatilitaet/", 3),
                          wiki("Behavioral Finance", 10)]),
        Module(id: "practice", number: 8, title: "Praxis in Österreich",
               blurb: "Depot, Broker, Sparplan und Steuern (KESt)",
               readings: [web("Vermögen aufbauen, sinnvoll investieren", "WU Wien – Moneywise", "https://www.wu.ac.at/moneywise/6-vermoegen-aufbauen-sinnvoll-investieren", 15),
                          web("Services für Anleger", "oesterreich.gv.at", "https://www.oesterreich.gv.at/themen/steuern_und_finanzen/services_fuer_anleger.html", 10),
                          web("Einkünfte aus Kapitalvermögen", "Finanzministerium (BMF)", "https://www.bmf.gv.at/themen/steuern/sparen-veranlagen/information-zu-einkuenften-aus-kapitalvermoegen.html", 10),
                          web("Realisierte Wertsteigerungen (Kursgewinne)", "Finanzministerium (BMF)", "https://www.bmf.gv.at/themen/steuern/sparen-veranlagen/substanzgewinne-bzw-einkuenfte-aus-realisierten-wertsteigerungen.html", 10),
                          web("Die Besteuerung von Wertpapieren", "WKO", "https://www.wko.at/steuern/besteuerung-wertpapieren", 15),
                          web("Reden wir über Geld – Sammelband 2024", "Finanzmarktaufsicht (FMA)", "https://www.fma.gv.at/wp-content/uploads/2025/12/RwueG_Sammelband-2024_25-03-11_2.pdf", 45)]),
    ]

    /// Term look-ups: the Wiener Börse lexicon where it has the term, else Wikipedia
    public static let lexicon: [String: String] = [
        "KGV": "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-k/kurs-gewinn-verhaeltnis/", "Dividende": "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-d/dividende/", "ETF": "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-e/etf/",
        "Börsengang": "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-i/ipo/", "Marktkapitalisierung": "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-m/marktkapitalisierung/", "Leerverkauf": "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-l/leerverkauf/",
        "Aktienindex": "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-a/aktienindex/", "Anleihe": "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-a/anleihe/", "Rating": "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-r/rating/", "Derivat": "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-d/derivate/",
        "Volatilität": "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-v/volatilitaet/", "Aktienrückkauf": "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-a/aktienrueckkauf/", "Free Cashflow": "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-c/cashflow/", "KESt": "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-k/kest/",
        "Inflation": "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-i/inflation/", "Wechselkurs": "https://www.wienerborse.at/wissen/boersenlexikon/buchstabe-w/wechselkurs/",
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
        Term(name: "Leitzins", wiki: "Leitzins", module: "macro", aliases: ["Leitzins", "Zinssenkung", "Zinserhöhung", "Zinsentscheid", "Zinspause", "interest rate", "rate cut", "rate cuts", "rate hike", "rate hikes"]),
        Term(name: "Inflation", wiki: "Inflation", module: "macro", aliases: ["Inflation", "Teuerung", "Verbraucherpreise", "CPI", "PCE"]),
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

    /// Every term look-up is either the Wiener Börse lexicon or German Wikipedia (for tests)
    static var lookupURLIsLexiconOrWiki: Bool {
        terms.allSatisfy { $0.lookupURL.hasPrefix("https://www.wienerborse.at/wissen/boersenlexikon/") || $0.lookupURL == $0.wikiURL }
    }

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
