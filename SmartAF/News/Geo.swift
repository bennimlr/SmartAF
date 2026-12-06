import Foundation

/// Erkennt anhand fester Namenslisten, welches Land eine Meldung betrifft (keine KI).
enum Region: String, CaseIterable, Identifiable, Codable {
    case europa, nahost, asien, amerika, afrika, ozeanien
    var id: String { rawValue }
    var title: String {
        switch self {
        case .europa: "Europa"
        case .nahost: "Nahost"
        case .asien: "Asien"
        case .amerika: "Amerika"
        case .afrika: "Afrika"
        case .ozeanien: "Ozeanien"
        }
    }
}

struct Country: Identifiable, Hashable {
    let id: String      // ISO-Code
    let name: String    // deutscher Name
    let region: Region
    /// Kleingeschriebene Wortanfänge (de + en): Land, Hauptstadt, Adjektiv
    let keys: [String]
}

enum Geo {
    static let countries: [Country] = [
        .init(id: "AT", name: "Österreich", region: .europa, keys: ["österreich", "austria", "wien", "vienna", "nationalrat", "bundeskanzler stocker", "fpö", "övp", "spö", "neos", "babler", "kickl", "stocker", "salzburg", "tirol", "kärnten", "steiermark", "vorarlberg", "burgenland", "niederösterreich", "oberösterreich", "graz", "linz", "innsbruck"]),
        .init(id: "DE", name: "Deutschland", region: .europa, keys: ["deutschland", "germany", "german", "berlin", "bundestag", "merz", "afd", "cdu", "csu", "spd", "grüne", "münchen", "munich", "hamburg", "bayern", "sachsen", "frankfurt"]),
        .init(id: "CH", name: "Schweiz", region: .europa, keys: ["schweiz", "switzerland", "swiss", "bern", "zürich", "zurich", "genf", "geneva"]),
        .init(id: "GB", name: "Großbritannien", region: .europa, keys: ["großbritannien", "britain", "british", "britisch", "london", "england", "scotland", "schottland", "starmer", "downing street", "uk "]),
        .init(id: "FR", name: "Frankreich", region: .europa, keys: ["frankreich", "france", "french", "französisch", "paris", "macron"]),
        .init(id: "IT", name: "Italien", region: .europa, keys: ["italien", "italy", "italian", "rom ", "rome", "meloni", "mailand", "milan"]),
        .init(id: "ES", name: "Spanien", region: .europa, keys: ["spanien", "spain", "spanish", "madrid", "sánchez", "barcelona"]),
        .init(id: "PL", name: "Polen", region: .europa, keys: ["polen", "poland", "polish", "polnisch", "warschau", "warsaw", "tusk"]),
        .init(id: "UA", name: "Ukraine", region: .europa, keys: ["ukrain", "kiew", "kyiv", "kiev", "selensk", "zelensk", "charkiw", "kharkiv", "odessa"]),
        .init(id: "RU", name: "Russland", region: .europa, keys: ["russland", "russia", "russisch", "kreml", "kremlin", "moskau", "moscow", "putin"]),
        .init(id: "HU", name: "Ungarn", region: .europa, keys: ["ungarn", "hungary", "hungarian", "budapest", "orbán", "orban"]),
        .init(id: "NL", name: "Niederlande", region: .europa, keys: ["niederlande", "netherlands", "dutch", "amsterdam", "den haag", "the hague"]),
        .init(id: "BE", name: "Belgien", region: .europa, keys: ["belgien", "belgium", "brüssel", "brussels"]),
        .init(id: "EU", name: "EU", region: .europa, keys: ["eu-", "eu ", "europäische union", "european union", "von der leyen", "eu-kommission", "europaparlament", "european commission"]),
        .init(id: "TR", name: "Türkei", region: .nahost, keys: ["türkei", "turkey", "türkiye", "erdoğan", "erdogan", "ankara", "istanbul"]),
        .init(id: "IL", name: "Israel", region: .nahost, keys: ["israel", "netanjahu", "netanyahu", "jerusalem", "tel aviv"]),
        .init(id: "PS", name: "Palästinensische Gebiete", region: .nahost, keys: ["gaza", "westjordanland", "west bank", "hamas", "palästin", "palestin"]),
        .init(id: "IR", name: "Iran", region: .nahost, keys: ["iran", "teheran", "tehran"]),
        .init(id: "SY", name: "Syrien", region: .nahost, keys: ["syrien", "syria", "damaskus", "damascus"]),
        .init(id: "LB", name: "Libanon", region: .nahost, keys: ["libanon", "lebanon", "beirut", "hisbollah", "hezbollah"]),
        .init(id: "SA", name: "Saudi-Arabien", region: .nahost, keys: ["saudi", "riad", "riyadh"]),
        .init(id: "CN", name: "China", region: .asien, keys: ["china", "chines", "peking", "beijing", "xi jinping", "shanghai", "taiwan", "hongkong", "hong kong"]),
        .init(id: "JP", name: "Japan", region: .asien, keys: ["japan", "tokio", "tokyo"]),
        .init(id: "IN", name: "Indien", region: .asien, keys: ["indien", "india", "indisch", "neu-delhi", "new delhi", "modi", "mumbai"]),
        .init(id: "KR", name: "Korea", region: .asien, keys: ["korea", "seoul", "pjöngjang", "pyongyang", "kim jong"]),
        .init(id: "PK", name: "Pakistan", region: .asien, keys: ["pakistan", "islamabad"]),
        .init(id: "AF", name: "Afghanistan", region: .asien, keys: ["afghanistan", "kabul", "taliban"]),
        .init(id: "US", name: "USA", region: .amerika, keys: ["usa", "u.s.", "us-", "vereinigte staaten", "united states", "amerikan", "american", "washington", "trump", "white house", "weißen haus", "weiße haus", "kongress", "congress", "senate", "senat", "new york", "kalifornien", "california", "texas", "pentagon"]),
        .init(id: "CA", name: "Kanada", region: .amerika, keys: ["kanada", "canada", "canadian", "ottawa", "carney", "toronto"]),
        .init(id: "MX", name: "Mexiko", region: .amerika, keys: ["mexiko", "mexico", "mexican", "sheinbaum"]),
        .init(id: "BR", name: "Brasilien", region: .amerika, keys: ["brasilien", "brazil", "lula", "são paulo", "rio de janeiro"]),
        .init(id: "AR", name: "Argentinien", region: .amerika, keys: ["argentinien", "argentina", "milei", "buenos aires"]),
        .init(id: "VE", name: "Venezuela", region: .amerika, keys: ["venezuela", "caracas", "maduro"]),
        .init(id: "ZA", name: "Südafrika", region: .afrika, keys: ["südafrika", "south africa", "johannesburg", "kapstadt", "cape town"]),
        .init(id: "EG", name: "Ägypten", region: .afrika, keys: ["ägypten", "egypt", "kairo", "cairo"]),
        .init(id: "SD", name: "Sudan", region: .afrika, keys: ["sudan", "khartum", "khartoum"]),
        .init(id: "NG", name: "Nigeria", region: .afrika, keys: ["nigeria", "lagos", "abuja"]),
        .init(id: "AU", name: "Australien", region: .ozeanien, keys: ["australien", "australia", "sydney", "canberra", "melbourne"]),
    ]

    static let byID: [String: Country] = Dictionary(uniqueKeysWithValues: countries.map { ($0.id, $0) })

    /// Länder, die im Text vorkommen (Treffer am Wortanfang), in Reihenfolge der Häufigkeit.
    static func countries(in text: String) -> [String] {
        let t = " " + text.lowercased().replacingOccurrences(of: #"[„“"'’«»:;,.!?()\[\]]"#, with: " ", options: .regularExpression) + " "
        var hits: [(String, Int)] = []
        for c in countries {
            var n = 0
            for k in c.keys {
                var range = t.startIndex..<t.endIndex
                while let r = t.range(of: k, range: range) {
                    let before = t[t.index(before: r.lowerBound)]
                    if before == " " || before == "-" { n += 1 }
                    range = r.upperBound..<t.endIndex
                }
            }
            if n > 0 { hits.append((c.id, n)) }
        }
        return hits.sorted { $0.1 > $1.1 }.map(\.0)
    }
}
