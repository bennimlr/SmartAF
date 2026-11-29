import Foundation
import SmartAFCore

/// The finer news facets of the Android app (android/.../ui/NewsPage.kt NewsFacets, Android 1.0.16), computed once here
/// so both apps show the same filters: 9 topics, 10 regions (a story can be about several), media country.
/// Keyword lists are generated from the Kotlin source; keep them in step.
enum Facets {
    static let regionWords: [(String, [String])] = [
        ("Österreich", ["österreich", "wien", "wiener", "nationalrat", "övp", "spö", "fpö", "neos", "stocker", "babler", "kickl", "steiermark", "tirol", "salzburg", "kärnten", "vorarlberg", "burgenland", "niederösterreich", "oberösterreich", "linz", "graz", "innsbruck", "austria", "austrian"]),
        ("Deutschland", ["deutschland", "deutsche ", "berlin", "bundestag", "bundesregierung", "merz", "scholz", "cdu", "csu", "spd", "afd", " fdp", "bsw", "bayern", "hamburg", "sachsen", "nrw", "münchen", "köln", "frankfurt", "germany", "german "]),
        ("Schweiz", ["schweiz", "schweizer", "zürich", " bern ", "genf", "basel", "switzerland", "swiss"]),
        ("Europa", [" eu ", " eu-", "europa", "europäisch", "brüssel", "von der leyen", "frankreich", " paris", "macron", "italien", " rom ", "meloni", "spanien", "madrid", "polen", "ungarn", "orbán", "orban", "niederlande", "belgien", "griechenland", "tschechien", "slowakei", "rumänien", "großbritannien", "london", "starmer", "europe", "european", "brussels", "france", "french", "italy", "spain", "poland", "hungary", "britain", "british", " uk ", "netherlands", "ireland", "irland", "schweden", "sweden", "dänemark", "norwegen", "finnland"]),
        ("USA", [" usa", " us-", " u.s.", "united states", " amerika", "washington", "trump", "white house", "weißes haus", "kongress", "congress", "senat", "senate", "new york", "kalifornien", "california", "texas", "florida", "democrats", "republicans", "demokraten", "republikaner"]),
        ("Nahost", ["israel", "gaza", "hamas", "hisbollah", "hezbollah", "libanon", "lebanon", "iran", "teheran", "syrien", "syria", "jemen", "yemen", "saudi", "netanjahu", "netanyahu", "westjordanland", "west bank", "irak", "iraq", "jordanien", "katar", "qatar", "türkei", "turkey", "erdogan"]),
        ("Russland & Ukraine", ["russland", "russia", "russisch", "russian", "moskau", "moscow", "kreml", "kremlin", "putin", "ukraine", "ukrain", "kiew", "kyiv", "selenskyj", "zelensky", "belarus"]),
        ("Asien", ["china", "chinesisch", "chinese", "peking", "beijing", "taiwan", "japan", "tokio", "tokyo", "korea", "indien", "india", "pakistan", "afghanistan", "taliban", "vietnam", "thailand", "indonesien", "indonesia", "philippinen", "philippines", "hongkong", "hong kong", "myanmar", "xi jinping"]),
        ("Afrika", ["afrika", "africa", "nigeria", "kenia", "kenya", "südafrika", "south africa", "äthiopien", "ethiopia", "sudan", "kongo", "congo", " mali", "ägypten", "egypt", "libyen", "libya", "somalia", "ruanda", "rwanda", "ghana", "marokko", "morocco", "algerien", "tunesien"]),
        ("Lateinamerika", ["brasilien", "brazil", "mexiko", "mexico", "argentinien", "argentina", "venezuela", "kolumbien", "colombia", "chile", "peru", "kuba", " cuba", "lula", "milei", "lateinamerika", "latin america", "ecuador", "bolivien", "haiti"])
    ]

    static let topicWords: [(String, [String])] = [
        ("Sport", ["fußball", "fussball", "bundesliga", "champions league", "europa league", "premier league", "tennis", "formel 1", "formel-1", "formula 1", "ski-", "skirennen", "weltcup", "world cup", "olympia", "olympic", "nba", "nfl", "nhl", "spieltag", "trainer", "torjäger", "elfmeter", "football", "soccer", " match ", " goal", " tor ", "sieg gegen", "win over", "medaille", "medal", " rennen", " race ", "wm-", "em-", " finale"]),
        ("Wirtschaft", ["wirtschaft", "konjunktur", "inflation", "zinsen", "ezb", "börse", "aktie", "dax", "unternehmen", "konzern", "bank", "arbeitsmarkt", "arbeitslos", "insolvenz", "zoll", "zölle", " handel", "steuer", "economy", "economic", "market", "stocks", "shares", "interest rate", "tariff", "trade", "company", "profit", "earnings", "recession", "gdp", "bip", "umsatz", " gewinn", " jobs ", "pleite", "investor", "preise", "prices"]),
        ("Technik", [" ki ", "künstliche intelligenz", " ai ", "artificial intelligence", "software", "internet", "digital", "smartphone", "apple", "google", "microsoft", "openai", "meta ", " chip", "halbleiter", "cyber", "hacker", " app ", "social media", "tiktok", "roboter", "robot", "tesla", "elektroauto", "electric car", "computer", " daten", " data ", "quantum", "quanten"]),
        ("Klima & Umwelt", ["klima", "climate", "erderwärmung", "global warming", "co2", "emission", "umwelt", "environment", "hitze", "heatwave", "dürre", "drought", "überschwemmung", "hochwasser", "flood", "waldbrand", "wildfire", "artensterben", "biodiversity", "energiewende", "solar", "windkraft", "wind power", "plastik", "plastic", "gletscher", "glacier", "cop3"]),
        ("Wissenschaft", ["forsch", "studie", "wissenschaft", "weltraum", "nasa", " esa ", "rakete", "physik", "astronom", "science", "research", "study", "space", "scientist", "archäolog", "archaeolog", "fossil", "dinosaur", "universität", "university", "entdeckt", "discovered", "teleskop", "telescope"]),
        ("Gesundheit", ["gesundheit", "krankheit", "virus", "impf", "klinik", "spital", "krankenhaus", "ärzt", "medizin", "pflege", "health", "disease", "vaccine", "hospital", "doctor", "cancer", "krebs", "nhs", "patient", "pandemie", "pandemic", "medikament", "drug", "therapie"]),
        ("Kultur", ["kultur", "film", "kino", "musik", "konzert", "buch", "roman", "literatur", "theater", " oper", "museum", "ausstellung", "kunst", "culture", "music", "book", "novel", "theatre", "exhibition", "artist", "festival", " band", "sänger", "singer", "musiker", "musician", "album", " song", " hits", "schauspieler", "actor", "actress", "regisseur", "oscar", "grammy", "rockstar", "popstar", "komponist", "composer", "dirigent", "serie", "netflix", "streaming"]),
        ("Politik", [" wahl", "election", "regierung", "government", "minister", "parlament", "parliament", "präsident", "president", "partei", "party", "koalition", "coalition", "krieg", " war in ", " war on ", "warfare", "gesetz", "senat", "senate", "kanzler", "chancellor", "abstimmung", "vote", "sanktion", "sanction", "diplomat", "gipfel", "summit", " nato", " eu ", " uno ", "united nations", "protest", "militär", "military", "armee", "army", "angriff", "attack", "waffenruhe", "ceasefire", "leadership", "regime", "politik", "politic", "bundestag", "nationalrat", "kongress", "congress", "asyl", "asylum", "migration", "grenze", "border", "trump", "putin", "selenskyj", "zelensky", "netanjahu", "netanyahu"])
    ]

    /// Section of the feed ("tagesschau – Wirtschaft") wins over keywords
    static let sectionTopic: [(String, String)] = [("sport", "Sport"), ("wirtschaft", "Wirtschaft"), ("business", "Wirtschaft"), ("economy", "Wirtschaft"), ("markets", "Wirtschaft"), ("technolog", "Technik"), ("tech", "Technik"), ("digital", "Technik"), ("climate", "Klima & Umwelt"), ("klima", "Klima & Umwelt"), ("environment", "Klima & Umwelt"), ("science", "Wissenschaft"), ("wissen", "Wissenschaft"), ("health", "Gesundheit"), ("gesundheit", "Gesundheit"), ("kultur", "Kultur"), ("culture", "Kultur"), ("entertainment", "Kultur"), ("arts", "Kultur"), ("panorama", "Panorama"), ("politik", "Politik"), ("politics", "Politik")]

    /// Sport results, weather, police briefs, live tickers, quizzes (Android News.lowValue)
    static let lowValuePatterns: [String] = ["bundesliga", "champions league", "europa league", "premier league", "fußball", "fussball", "spieltag", "tennis", "formel 1", "formel-1", "ski-", "skirennen", "weltcup", "nba", "nfl", "\\bmatch\\b", "transfer", "torjäger", "\\btor\\b", "elfmeter", "football", "soccer", "\\bwetter\\b", "wetterbericht", "weather", "forecast", "polizei", "festgenommen", "unfall", "verletzt", "einbruch", "raub", "messerangriff", "police", "arrested", "crash", "liveblog", "live-blog", "liveticker", "\\+\\+\\+", "^live:", "\\blive\\b:", "horoskop", "lotto", "quiz", "rätsel", "in bildern", "in pictures", "bilder des tages", "gewinnspiel", "newsletter", "podcast:"]
    static let lowValue = try! NSRegularExpression(pattern: lowValuePatterns.joined(separator: "|"), options: [.caseInsensitive])

    /// Celebrities and royals: shown only when asked for (like Sport)
    static let celebrityWords = ["promi", "royal", "royals", "prinz ", "prinzessin", "könig charles", "king charles", "prince ", "princess",
        "kardashian", "influencer", "dschungelcamp", "reality-star", "realitystar", "celebrity", "celebrities", "hollywood-star", "topmodel",
        "taylor swift", "beyoncé", "heidi klum", "lugner", "society-", "red carpet", "roter teppich", "liebes-aus", "ehe-aus", "hochzeit von"]

    static func text(_ title: String, _ summary: String) -> String { " " + (title + " " + String(summary.prefix(300))).lowercased() + " " }

    static func mediaCountry(_ source: String) -> String {
        if let c = OutletCatalog.shared.outlet(for: source)?.country.uppercased(), c.count == 2 { return c }
        return Outlets.info(source)?.country ?? "INT"
    }

    static func topic(title: String, summary: String, source: String) -> String {
        let t = text(title, summary)
        let section = source.lowercased().components(separatedBy: " – ").dropFirst().joined(separator: " ")
        if let s = sectionTopic.first(where: { !section.isEmpty && section.contains($0.0) }) { return s.1 }
        // Sport needs two sport words without a sport section ("goal", "race" alone are too common)
        let scored = topicWords.map { (name, words) in (name, words.filter { t.contains($0) }.count) }.filter { $0.1 > 0 && ($0.0 != "Sport" || $0.1 >= 2) }
        let best = scored.max { a, b in a.1 != b.1 ? a.1 < b.1 : (a.0 == "Politik" ? 0 : 1) < (b.0 == "Politik" ? 0 : 1) }
        return best?.0 ?? "Panorama"
    }

    static func regions(title: String, summary: String, source: String) -> [String] {
        let t = text(title, summary)
        var out = regionWords.filter { $0.1.contains { t.contains($0) } }.map(\.0)
        let section = source.lowercased().components(separatedBy: " – ").dropFirst().joined(separator: " ")
        if out.isEmpty, section.contains("inland") || section.isEmpty {
            switch mediaCountry(source) { case "AT": out = ["Österreich"]; case "DE": out = ["Deutschland"]; case "CH": out = ["Schweiz"]; default: break }
        }
        return out
    }

    static func isLowValue(_ title: String) -> Bool {
        lowValue.firstMatch(in: title, range: NSRange(title.startIndex..., in: title)) != nil
    }

    static func isCelebrity(title: String, summary: String) -> Bool {
        let t = text(title, summary)
        return celebrityWords.contains { t.contains($0) }
    }

    /// Proper names in a title, split at hyphens and lowercased (Android Kontrast.entities + News.names)
    static func names(_ title: String) -> Set<String> {
        let words = title.components(separatedBy: CharacterSet.letters.union(.decimalDigits).union(CharacterSet(charactersIn: "-")).inverted).filter { !$0.isEmpty }
        var out = Set<String>()
        for (i, w) in words.enumerated() where w.count >= 3 && w.first!.isUppercase && (i > 0 || w.dropFirst().contains { $0.isUppercase })
            && !["der", "die", "das", "the", "und", "and"].contains(w.lowercased()) {
            for part in w.split(separator: "-") where part.count >= 3 { out.insert(part.lowercased()) }
        }
        return out
    }
}
