import Foundation

/// A human-made source: a YouTube channel (by handle), an RSS/Atom feed of a publication, or a podcast feed.
public struct ContentSource: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case youtube, feed, podcast

        /// Unknown kinds (from a newer app version) fall back to a plain feed instead of failing the whole file
        public init(from decoder: Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(String.self)
            self = Kind(rawValue: raw) ?? .feed
        }
    }
    public var kind: Kind
    /// YouTube: handle without "@"; feed / podcast: URL
    public var value: String
    public var name: String
    public var language: String  // "de" / "en"
    /// Behind a paywall (subscription). Only headlines and teasers from the RSS feed are shown;
    /// reading happens on the publisher's site with the user's own login.
    public var paid: Bool
    /// Built-in source that is off until the user switches it on under "Quellen"
    public var optional: Bool
    public var id: String { "\(kind.rawValue):\(value)" }

    public init(kind: Kind, value: String, name: String, language: String = "en", paid: Bool = false, optional: Bool = false) {
        self.kind = kind; self.value = value; self.name = name; self.language = language
        self.paid = paid; self.optional = optional
    }

    enum CodingKeys: String, CodingKey { case kind, value, name, language, paid, optional }

    /// Lenient: older saved JSON has no `paid` / `optional`
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(Kind.self, forKey: .kind)
        value = try c.decode(String.self, forKey: .value)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? value
        language = try c.decodeIfPresent(String.self, forKey: .language) ?? "en"
        paid = try c.decodeIfPresent(Bool.self, forKey: .paid) ?? false
        optional = try c.decodeIfPresent(Bool.self, forKey: .optional) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(kind, forKey: .kind)
        try c.encode(value, forKey: .value)
        try c.encode(name, forKey: .name)
        try c.encode(language, forKey: .language)
        if paid { try c.encode(paid, forKey: .paid) }
        if optional { try c.encode(optional, forKey: .optional) }
    }

    public static func yt(_ handle: String, _ name: String, _ lang: String = "en") -> ContentSource { .init(kind: .youtube, value: handle, name: name, language: lang) }
    public static func feed(_ url: String, _ name: String, _ lang: String = "en") -> ContentSource { .init(kind: .feed, value: url, name: name, language: lang) }
    public static func pod(_ url: String, _ name: String, _ lang: String = "en") -> ContentSource { .init(kind: .podcast, value: url, name: name, language: lang) }
    /// Subscription source: off by default, marked "Abo"
    public static func paid(_ url: String, _ name: String, _ lang: String = "en") -> ContentSource {
        .init(kind: .feed, value: url, name: name, language: lang, paid: true, optional: true)
    }
}

/// A topic page of the app. `vitalPages` are sections of Wikipedia's "Vital articles" lists – articles
/// that Wikipedia editors picked as important (not trivia), written and checked by people.
public struct Topic: Identifiable, Hashable, Sendable {
    public let id: String
    public let emoji: String
    public let name: String
    public let blurb: String
    public let cardCategories: Set<String>
    public let vitalPages: [String]
    public let sources: [ContentSource]

    /// Topic pages without Wikipedia lists (e.g. news) have no "Entdecken" tab
    public var hasDiscovery: Bool { !vitalPages.isEmpty }
}

// All feeds below were checked (HTTP 200, items parse) on 2026-11-27.
public enum Topics {
    public static let all: [Topic] = [
        Topic(id: "history", emoji: "🏛️", name: "Geschichte", blurb: "Epochen, Wendepunkte und wie wir hierher kamen",
              cardCategories: ["history"], vitalPages: ["History"],
              sources: [.yt("OverSimplified", "OverSimplified"), .yt("KingsandGenerals", "Kings and Generals"),
                        .yt("TerraXHistory", "Terra X History", "de"), .yt("historiacivilis", "Historia Civilis"),
                        .yt("MrWissen2goGeschichte", "MrWissen2go Geschichte", "de"),
                        .feed("https://www.smithsonianmag.com/rss/history/", "Smithsonian – History"),
                        .pod("https://geschichten-aus-der-geschichte.podigee.io/feed/mp3", "Geschichten aus der Geschichte", "de"),
                        .pod("https://cdn.julephosting.de/podcasts/1357-terra-x-history-der-podcast/feed.rss", "Terra X History – Der Podcast", "de"),
                        .pod("https://podcasts.files.bbci.co.uk/b006qykl.rss", "BBC In Our Time"),
                        .paid("https://www.spiegel.de/geschichte/index.rss", "SPIEGEL Geschichte", "de")]),
        Topic(id: "people", emoji: "👤", name: "Menschen", blurb: "Leben, die die Welt verändert haben",
              cardCategories: [], vitalPages: ["People"],
              sources: [.yt("TEDEd", "TED-Ed")]),
        Topic(id: "geography", emoji: "🌍", name: "Geographie & Länder", blurb: "Orte, Grenzen, Landschaften und warum sie so sind",
              cardCategories: ["geography"], vitalPages: ["Geography"],
              sources: [.yt("RealLifeLore", "RealLifeLore"), .yt("Wendoverproductions", "Wendover Productions"),
                        .yt("GeographyNow", "Geography Now"),
                        .feed("https://www.theguardian.com/global-development/rss", "The Guardian – Global development")]),
        Topic(id: "society", emoji: "🗳️", name: "Politik, Wirtschaft & Gesellschaft", blurb: "Wie Staaten, Märkte und Menschen zusammen funktionieren",
              cardCategories: ["politics", "geo", "economy", "money", "law"], vitalPages: ["Society and social sciences"],
              sources: [.feed("https://ourworldindata.org/atom.xml", "Our World in Data"),
                        .yt("Simplicissimus", "Simplicissimus", "de"), .yt("MrWissen2go", "MrWissen2go", "de"),
                        .yt("PolyMatter", "PolyMatter"), .yt("EconomicsExplained", "Economics Explained"), .yt("CGPGrey", "CGP Grey"),
                        .feed("https://www.theguardian.com/business/economics/rss", "The Guardian – Economics"),
                        .feed("https://www.theguardian.com/society/rss", "The Guardian – Society"),
                        .feed("https://feeds.bbci.co.uk/news/business/rss.xml", "BBC – Business"),
                        .feed("https://www.tagesschau.de/wirtschaft/index~rss2.xml", "tagesschau – Wirtschaft", "de"),
                        .pod("https://feeds.simplecast.com/Y8lFbOT4", "Freakonomics Radio"),
                        .pod("https://feeds.lagedernation.org/feeds/ldn-mp3.xml", "Lage der Nation", "de"),
                        .paid("https://www.economist.com/leaders/rss.xml", "The Economist – Leaders"),
                        .paid("https://www.economist.com/briefing/rss.xml", "The Economist – Briefing"),
                        .paid("https://www.economist.com/finance-and-economics/rss.xml", "The Economist – Finance & economics"),
                        .paid("https://www.economist.com/international/rss.xml", "The Economist – International"),
                        .paid("https://www.ft.com/world?format=rss", "Financial Times – World"),
                        .paid("https://www.ft.com/global-economy?format=rss", "Financial Times – Global Economy"),
                        .paid("https://rss.nytimes.com/services/xml/rss/nyt/World.xml", "New York Times – World"),
                        .paid("https://rss.nytimes.com/services/xml/rss/nyt/Economy.xml", "New York Times – Economy"),
                        .paid("https://feeds.washingtonpost.com/rss/world", "Washington Post – World"),
                        .paid("https://feeds.washingtonpost.com/rss/politics", "Washington Post – Politics"),
                        .paid("https://rss.sueddeutsche.de/rss/Politik", "Süddeutsche – Politik", "de"),
                        .paid("https://newsfeed.zeit.de/politik/index", "ZEIT – Politik", "de"),
                        .paid("https://www.spiegel.de/ausland/index.rss", "SPIEGEL – Ausland", "de"),
                        .paid("https://www.derstandard.at/rss/international", "Der Standard – International", "de")]),
        Topic(id: "science", emoji: "🔬", name: "Naturwissenschaft & Weltall", blurb: "Physik, Chemie, Erde und Universum",
              cardCategories: ["science", "nature"], vitalPages: ["Physical sciences"],
              sources: [.yt("kurzgesagt", "Kurzgesagt"), .yt("KurzgesagtDE", "Dinge Erklärt – Kurzgesagt", "de"),
                        .yt("veritasium", "Veritasium"), .yt("pbsspacetime", "PBS Space Time"),
                        .yt("TerraXLeschundCo", "Terra X Lesch & Co", "de"), .yt("minutephysics", "MinutePhysics"),
                        .feed("https://www.quantamagazine.org/feed/", "Quanta Magazine"),
                        .feed("https://www.spektrum.de/alias/rss/spektrum-de-rss-feed/996406", "Spektrum.de", "de"),
                        .feed("https://www.quarks.de/feed/", "Quarks", "de"),
                        .feed("https://theconversation.com/global/articles.atom", "The Conversation"),
                        .feed("https://rss.orf.at/science.xml", "science.ORF.at", "de"),
                        .feed("https://www.tagesschau.de/wissen/index~rss2.xml", "tagesschau – Wissen", "de"),
                        .feed("https://www.zdf.de/rss/zdf/wissen", "ZDF – Wissen", "de"),
                        .feed("https://feeds.bbci.co.uk/news/science_and_environment/rss.xml", "BBC – Science & Environment"),
                        .feed("https://www.theguardian.com/science/rss", "The Guardian – Science"),
                        .feed("https://www.nasa.gov/feeds/iotd-feed/", "NASA Image of the Day"),
                        .pod("https://www.deutschlandfunk.de/forschung-aktuell-102.xml", "Deutschlandfunk – Hintergrund Wissen", "de"),
                        .pod("https://feeds.br.de/radiowissen/feed.xml", "BR radioWissen", "de"),
                        .pod("https://www1.wdr.de/mediathek/audio/daily-quarks/daily-quarks-podcast-104.podcast", "Quarks Daily", "de"),
                        .pod("https://sciencebusterspodcast.podigee.io/feed/mp3", "Science Busters", "de"),
                        .pod("https://feeds.simplecast.com/EmVW7VGp", "Radiolab"),
                        .paid("https://www.economist.com/science-and-technology/rss.xml", "The Economist – Science & technology"),
                        .paid("https://rss.nytimes.com/services/xml/rss/nyt/Science.xml", "New York Times – Science"),
                        .paid("https://rss.nytimes.com/services/xml/rss/nyt/Space.xml", "New York Times – Space"),
                        .paid("https://www.ft.com/science?format=rss", "Financial Times – Science"),
                        .paid("https://rss.sueddeutsche.de/rss/Wissen", "Süddeutsche – Wissen", "de"),
                        .paid("https://www.spiegel.de/wissenschaft/index.rss", "SPIEGEL – Wissenschaft", "de"),
                        .paid("https://www.derstandard.at/rss/wissenschaft", "Der Standard – Wissenschaft", "de")]),
        Topic(id: "body", emoji: "🫀", name: "Körper, Gesundheit & Psyche", blurb: "Biologie, Medizin und wie unser Kopf funktioniert",
              cardCategories: ["health", "mind", "safety"], vitalPages: ["Biology and health sciences"],
              sources: [.yt("maiThinkX", "maiThink X (maiLab)", "de"), .yt("journeytomicro", "Journey to the Microcosmos"),
                        .yt("SciShow", "SciShow"), .yt("crashcourse", "CrashCourse"),
                        .feed("https://feeds.bbci.co.uk/news/health/rss.xml", "BBC – Health"),
                        .pod("https://www1.wdr.de/wdr/mediathek/audio/quarks-science-cops/science-cops-100.podcast", "Quarks Science Cops", "de"),
                        .pod("https://feeds.simplecast.com/NM3_bR51", "ZEIT WISSEN – Woher weißt Du das?", "de"),
                        .pod("https://feeds.simplecast.com/kwWc0lhf", "Hidden Brain"),
                        .paid("https://rss.nytimes.com/services/xml/rss/nyt/Health.xml", "New York Times – Health")]),
        Topic(id: "tech", emoji: "⚙️", name: "Technik & Ingenieurwesen", blurb: "Wie Dinge gebaut werden und funktionieren",
              cardCategories: ["tech", "aviation"], vitalPages: ["Technology"],
              sources: [.yt("RealEngineering", "Real Engineering"), .yt("TechnologyConnections", "Technology Connections"),
                        .yt("PracticalEngineeringChannel", "Practical Engineering"), .yt("Computerphile", "Computerphile"),
                        .yt("smartereveryday", "Smarter Every Day"),
                        .feed("https://feeds.arstechnica.com/arstechnica/features", "Ars Technica – Features"),
                        .feed("https://www.theguardian.com/technology/rss", "The Guardian – Technology"),
                        .feed("https://feeds.bbci.co.uk/news/technology/rss.xml", "BBC – Technology"),
                        .paid("https://www.ft.com/technology?format=rss", "Financial Times – Technology"),
                        .paid("https://rss.nytimes.com/services/xml/rss/nyt/Technology.xml", "New York Times – Technology"),
                        .paid("https://feeds.washingtonpost.com/rss/business/technology", "Washington Post – Technology")]),
        Topic(id: "math", emoji: "📐", name: "Mathematik & Logik", blurb: "Muster, Beweise und Denkwerkzeuge",
              cardCategories: [], vitalPages: ["Mathematics"],
              sources: [.yt("3blue1brown", "3Blue1Brown"), .yt("numberphile", "Numberphile"), .yt("standupmaths", "Stand-up Maths")]),
        Topic(id: "culture", emoji: "🎨", name: "Kunst, Musik & Literatur", blurb: "Werke, Stile und die Menschen dahinter",
              cardCategories: ["art", "music", "literature", "film"], vitalPages: ["Arts"],
              sources: [.yt("GreatArtExplained", "Great Art Explained"), .yt("12tone", "12tone"), .yt("Nerdwriter1", "Nerdwriter1"),
                        .feed("https://www.smithsonianmag.com/rss/arts-culture/", "Smithsonian – Arts & Culture"),
                        .feed("https://www.theguardian.com/books/rss", "The Guardian – Books"),
                        .feed("https://www.theguardian.com/artanddesign/rss", "The Guardian – Art & design"),
                        .paid("https://www.economist.com/culture/rss.xml", "The Economist – Culture"),
                        .paid("https://rss.nytimes.com/services/xml/rss/nyt/ArtandDesign.xml", "New York Times – Art & Design"),
                        .paid("https://rss.nytimes.com/services/xml/rss/nyt/Books.xml", "New York Times – Books")]),
        Topic(id: "philosophy", emoji: "🤔", name: "Philosophie & Religion", blurb: "Große Fragen und wie Menschen sie beantwortet haben",
              cardCategories: ["philosophy", "religion"], vitalPages: ["Philosophy and religion"],
              sources: [.feed("https://aeon.co/feed.rss", "Aeon Essays"),
                        .feed("https://www.theguardian.com/news/series/the-long-read/rss", "The Guardian – The Long Read")]),
        Topic(id: "everyday", emoji: "🗣️", name: "Sprache, Alltag & Sport", blurb: "Wörter, Gewohnheiten, Spiele und Dinge um uns herum",
              cardCategories: ["language", "italian", "everyday", "sport"], vitalPages: ["Everyday life"],
              sources: [.yt("NativLang", "NativLang"), .yt("Langfocus", "Langfocus"), .yt("TomScottGo", "Tom Scott")]),
        // "Börse & Wirtschaft" (Markets.swift): no Wikipedia discovery, its own page with the learning path
        Topic(id: "markets", emoji: "📈", name: "Börse & Wirtschaft", blurb: "Aktien, Märkte und Wirtschaft verstehen – von Grund auf",
              cardCategories: ["money"], vitalPages: [],
              sources: [.feed("https://de.finance.yahoo.com/rss/topstories", "Yahoo Finanzen", "de"),
                        .feed("https://news.google.com/rss/search?q=site:reuters.com+(markets+OR+business+OR+economy)+when:2d&hl=en-US&gl=US&ceid=US:en", "Reuters – Wirtschaft"),
                        .feed("https://www.cnbc.com/id/10000664/device/rss/rss.html", "CNBC – Finance"),
                        .feed("https://www.cnbc.com/id/20910258/device/rss/rss.html", "CNBC – Economy"),
                        .feed("https://www.theguardian.com/business/stock-markets/rss", "The Guardian – Markets"),
                        .feed("https://www.tagesschau.de/wirtschaft/finanzen/index~rss2.xml", "tagesschau – Finanzen", "de"),
                        .feed("https://www.handelsblatt.com/contentexport/feed/finanzen", "Handelsblatt – Finanzen", "de"),
                        .feed("https://www.diepresse.com/rss/wirtschaft", "Die Presse – Wirtschaft", "de"),
                        .feed("https://www.ecb.europa.eu/rss/press.html", "EZB – Pressemitteilungen"),
                        .paid("https://www.derstandard.at/rss/wirtschaft", "Der Standard – Wirtschaft", "de"),
                        .yt("Finanzfluss", "Finanzfluss", "de"), .yt("Finanztip", "Finanztip", "de"),
                        .yt("AswathDamodaranonValuation", "Aswath Damodaran"), .yt("ThePlainBagel", "The Plain Bagel"),
                        .yt("BenFelixCSI", "Ben Felix"), .yt("PBoyle", "Patrick Boyle"),
                        .pod("https://feeds.npr.org/510289/podcast.xml", "Planet Money"),
                        .pod("https://feeds.npr.org/510325/podcast.xml", "The Indicator from Planet Money"),
                        .pod("https://feeds.transistor.fm/acquired", "Acquired")]),
        Topic(id: "news", emoji: "📰", name: "Nachrichten & Hintergrund", blurb: "Was in der Welt passiert – von großen Redaktionen",
              cardCategories: [], vitalPages: [],
              sources: [.feed("https://www.tagesschau.de/index~rss2.xml", "tagesschau", "de"),
                        .feed("https://www.tagesschau.de/ausland/index~rss2.xml", "tagesschau – Ausland", "de"),
                        .feed("https://www.zdfheute.de/rss/zdf/nachrichten", "ZDFheute", "de"),
                        .feed("https://rss.orf.at/news.xml", "ORF News", "de"),
                        .feed("https://rss.dw.com/rdf/rss-de-all", "Deutsche Welle", "de"),
                        .feed("https://feeds.bbci.co.uk/news/rss.xml", "BBC News"),
                        .feed("https://feeds.bbci.co.uk/news/world/rss.xml", "BBC – World"),
                        .feed("https://rss.dw.com/rdf/rss-en-all", "DW (English)"),
                        .feed("https://www.theguardian.com/international/rss", "The Guardian"),
                        .feed("https://www.theguardian.com/world/rss", "The Guardian – World"),
                        .paid("https://www.ft.com/rss/home/international", "Financial Times"),
                        .paid("https://www.ft.com/companies?format=rss", "Financial Times – Companies"),
                        .paid("https://www.ft.com/markets?format=rss", "Financial Times – Markets"),
                        .paid("https://www.ft.com/opinion?format=rss", "Financial Times – Opinion"),
                        .paid("https://www.economist.com/the-world-this-week/rss.xml", "The Economist – The world this week"),
                        .paid("https://www.economist.com/europe/rss.xml", "The Economist – Europe"),
                        .paid("https://www.economist.com/business/rss.xml", "The Economist – Business"),
                        .paid("https://rss.nytimes.com/services/xml/rss/nyt/HomePage.xml", "New York Times"),
                        .paid("https://feeds.washingtonpost.com/rss/national", "Washington Post – U.S."),
                        .paid("https://rss.sueddeutsche.de/rss/Topthemen", "Süddeutsche Zeitung", "de"),
                        .paid("https://www.spiegel.de/schlagzeilen/index.rss", "DER SPIEGEL", "de"),
                        .paid("https://newsfeed.zeit.de/index", "DIE ZEIT", "de"),
                        .paid("https://www.derstandard.at/rss", "Der Standard", "de")]),
    ]

    /// Channel ids of the built-in YouTube handles (checked 2026-11-27), so videos load without scraping the channel page
    public static let knownChannelIDs: [String: String] = [
        "OverSimplified": "UCNIuvl7V8zACPpTmmNIqP2A", "KingsandGenerals": "UCMmaBzfCCwZ2KqaBJjkj0fw",
        "TerraXHistory": "UCA3mpqm67CpJ13YfA8qAnow", "historiacivilis": "UCv_vLHiWVBh_FR9vbeuiY-A",
        "MrWissen2goGeschichte": "UCsVWpmoRsNAWZb59b6Pt9Kg", "TEDEd": "UCsooa4yRKGN_zEE8iknghZA",
        "RealLifeLore": "UCP5tjEmvPItGyLhmjdwP7Ww", "Wendoverproductions": "UC9RM-iSvTu1uPJb8X5yp3EQ",
        "GeographyNow": "UCmmPgObSUPw1HL2lq6H4ffA", "Simplicissimus": "UCKGMHVipEvuZudhHD05FOYA",
        "MrWissen2go": "UCZHpIFMfoJJ_1QxNGLJTzyA", "PolyMatter": "UCgNg3vwj3xt7QOrcIDaHdFg",
        "EconomicsExplained": "UCZ4AMrDcNrfy3X6nsU8-rPg", "CGPGrey": "UC2C_jShtL725hvbm1arSV9w",
        "kurzgesagt": "UCsXVk37bltHxD1rDPwtNM8Q", "KurzgesagtDE": "UCwRH985XgMYXQ6NxXDo8npw",
        "veritasium": "UCHnyfMqiRRG1u-2MsSQLbXA", "pbsspacetime": "UC7_gcs09iThXybpVgjHZ_7g",
        "TerraXLeschundCo": "UC5E9-r42JlymhLPnDv2wHuA", "minutephysics": "UCUHW94eEFW7hkUMVaZz4eDg",
        "maiThinkX": "UCyHDQ5C6z1NDmJ4g6SerW8g", "journeytomicro": "UCBbnbBWJtwsf0jLGUwX5Q3g",
        "SciShow": "UCZYTClx2T1of7BRZ86-8fow", "crashcourse": "UCX6b17PVsYBQ0ip5gyeme-Q",
        "RealEngineering": "UCR1IuLEqb6UEA_zQ81kwXfg", "TechnologyConnections": "UCy0tKL1T7wFoYcxCe0xjN6Q",
        "PracticalEngineeringChannel": "UCMOqf8ab-42UUQIdVoKwjlQ", "Computerphile": "UC9-y-6csu5WGm29I7JiwpnA",
        "smartereveryday": "UC6107grRI4m0o2-emgoDnAA", "3blue1brown": "UCYO_jab_esuFRV4b17AJtAw",
        "numberphile": "UCoxcjq-8xIDTYp3uz647V5A", "standupmaths": "UCSju5G2aFaWMqn-_0YBtq5A",
        "GreatArtExplained": "UCePDFpCr78_qmVtpoB1Axaw", "12tone": "UCTUtqcDkzw7bisadh6AOx5w",
        "Nerdwriter1": "UCJkMlOu7faDgqh4PfzbpLdg", "NativLang": "UCMk_WSPy3EE16aK5HLzCJzw",
        "Langfocus": "UCNhX3WQEkraW3VHPyup8jkQ", "TomScottGo": "UCBa659QWEk1AI4Tg--mrJ2A",
        // checked 2026-11-30
        "Finanzfluss": "UCeARcCUiZg79SQQ-2_XNlXQ", "Finanztip": "UC-muQylmRx61Mt6U1oDSEVA",
        "AswathDamodaranonValuation": "UCLvnJL8htRR1T9cbSccaoVw", "ThePlainBagel": "UCFCEuCsyWP0YkP3CZ3Mr01Q",
        "BenFelixCSI": "UCDXTQ8nWmx_EhZ2v-kp7QxA", "PBoyle": "UCASM0cgfkJxQ1ICmRilfHLw",
    ]

    public static func byID(_ id: String) -> Topic? { all.first { $0.id == id } }

    /// Topic of a card category (own categories and "other" have none)
    public static func forCategory(_ key: String) -> Topic? { all.first { $0.cardCategories.contains(key) } }

    /// One topic per day, rotating, so "Heute" shows something different each day (only topics with discoveries)
    public static func ofDay(_ dayKey: String) -> Topic {
        let pool = all.filter(\.hasDiscovery)
        let n = DayKey.diffDays(dayKey, "2026-01-01")
        return pool[((n % pool.count) + pool.count) % pool.count]
    }
}
