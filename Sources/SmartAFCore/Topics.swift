import Foundation

/// A human-made source: a YouTube channel (by handle) or an RSS/Atom feed of a publication.
public struct ContentSource: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable { case youtube, feed }
    public var kind: Kind
    /// YouTube: handle without "@"; feed: URL
    public var value: String
    public var name: String
    public var language: String  // "de" / "en"
    public var id: String { "\(kind.rawValue):\(value)" }

    public init(kind: Kind, value: String, name: String, language: String = "en") {
        self.kind = kind; self.value = value; self.name = name; self.language = language
    }
    public static func yt(_ handle: String, _ name: String, _ lang: String = "en") -> ContentSource { .init(kind: .youtube, value: handle, name: name, language: lang) }
    public static func feed(_ url: String, _ name: String, _ lang: String = "en") -> ContentSource { .init(kind: .feed, value: url, name: name, language: lang) }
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
}

public enum Topics {
    public static let all: [Topic] = [
        Topic(id: "history", emoji: "🏛️", name: "Geschichte", blurb: "Epochen, Wendepunkte und wie wir hierher kamen",
              cardCategories: ["history"], vitalPages: ["History"],
              sources: [.yt("OverSimplified", "OverSimplified"), .yt("KingsandGenerals", "Kings and Generals"),
                        .yt("TerraXHistory", "Terra X History", "de"), .yt("historiacivilis", "Historia Civilis"),
                        .feed("https://www.smithsonianmag.com/rss/history/", "Smithsonian – History")]),
        Topic(id: "people", emoji: "👤", name: "Menschen", blurb: "Leben, die die Welt verändert haben",
              cardCategories: [], vitalPages: ["People"],
              sources: [.yt("TEDEd", "TED-Ed")]),
        Topic(id: "geography", emoji: "🌍", name: "Geographie & Länder", blurb: "Orte, Grenzen, Landschaften und warum sie so sind",
              cardCategories: ["geography"], vitalPages: ["Geography"],
              sources: [.yt("RealLifeLore", "RealLifeLore"), .yt("Wendoverproductions", "Wendover Productions"),
                        .yt("GeographyNow", "Geography Now"),
                        .feed("https://earthobservatory.nasa.gov/feeds/image-of-the-day.rss", "NASA Earth Observatory")]),
        Topic(id: "society", emoji: "🗳️", name: "Politik, Wirtschaft & Gesellschaft", blurb: "Wie Staaten, Märkte und Menschen zusammen funktionieren",
              cardCategories: ["politics", "geo", "economy", "money", "law"], vitalPages: ["Society and social sciences"],
              sources: [.feed("https://ourworldindata.org/atom.xml", "Our World in Data"),
                        .yt("Simplicissimus", "Simplicissimus", "de"), .yt("PolyMatter", "PolyMatter"),
                        .yt("EconomicsExplained", "Economics Explained"), .yt("CGPGrey", "CGP Grey")]),
        Topic(id: "science", emoji: "🔬", name: "Naturwissenschaft & Weltall", blurb: "Physik, Chemie, Erde und Universum",
              cardCategories: ["science", "nature"], vitalPages: ["Physical sciences"],
              sources: [.yt("kurzgesagt", "Kurzgesagt"), .yt("veritasium", "Veritasium"), .yt("pbsspacetime", "PBS Space Time"),
                        .yt("TerraXLeschundCo", "Terra X Lesch & Co", "de"), .yt("minutephysics", "MinutePhysics"),
                        .feed("https://www.quantamagazine.org/feed/", "Quanta Magazine"),
                        .feed("https://apod.nasa.gov/apod.rss", "NASA Astronomy Picture of the Day")]),
        Topic(id: "body", emoji: "🫀", name: "Körper, Gesundheit & Psyche", blurb: "Biologie, Medizin und wie unser Kopf funktioniert",
              cardCategories: ["health", "mind", "safety"], vitalPages: ["Biological and health sciences"],
              sources: [.yt("maiLab", "maiLab", "de"), .yt("journeytomicro", "Journey to the Microcosmos"),
                        .yt("SciShow", "SciShow"), .yt("crashcourse", "CrashCourse")]),
        Topic(id: "tech", emoji: "⚙️", name: "Technik & Ingenieurwesen", blurb: "Wie Dinge gebaut werden und funktionieren",
              cardCategories: ["tech", "aviation"], vitalPages: ["Technology"],
              sources: [.yt("RealEngineering", "Real Engineering"), .yt("TechnologyConnections", "Technology Connections"),
                        .yt("PracticalEngineeringChannel", "Practical Engineering"), .yt("Computerphile", "Computerphile"),
                        .yt("smartereveryday", "Smarter Every Day"),
                        .feed("https://feeds.arstechnica.com/arstechnica/features", "Ars Technica – Features")]),
        Topic(id: "math", emoji: "📐", name: "Mathematik & Logik", blurb: "Muster, Beweise und Denkwerkzeuge",
              cardCategories: [], vitalPages: ["Mathematics"],
              sources: [.yt("3blue1brown", "3Blue1Brown"), .yt("numberphile", "Numberphile"), .yt("standupmaths", "Stand-up Maths")]),
        Topic(id: "culture", emoji: "🎨", name: "Kunst, Musik & Literatur", blurb: "Werke, Stile und die Menschen dahinter",
              cardCategories: ["art", "music", "literature", "film"], vitalPages: ["Arts"],
              sources: [.yt("GreatArtExplained", "Great Art Explained"), .yt("12tone", "12tone"), .yt("Nerdwriter1", "Nerdwriter1"),
                        .feed("https://www.smithsonianmag.com/rss/arts-culture/", "Smithsonian – Arts & Culture")]),
        Topic(id: "philosophy", emoji: "🤔", name: "Philosophie & Religion", blurb: "Große Fragen und wie Menschen sie beantwortet haben",
              cardCategories: ["philosophy", "religion"], vitalPages: ["Philosophy and religion"],
              sources: [.feed("https://aeon.co/feed.rss", "Aeon Essays")]),
        Topic(id: "everyday", emoji: "🗣️", name: "Sprache, Alltag & Sport", blurb: "Wörter, Gewohnheiten, Spiele und Dinge um uns herum",
              cardCategories: ["language", "italian", "everyday", "sport"], vitalPages: ["Everyday life"],
              sources: [.yt("NativLang", "NativLang"), .yt("Langfocus", "Langfocus"), .yt("TomScottGo", "Tom Scott")]),
    ]

    public static func byID(_ id: String) -> Topic? { all.first { $0.id == id } }

    /// Topic of a card category (own categories and "other" have none)
    public static func forCategory(_ key: String) -> Topic? { all.first { $0.cardCategories.contains(key) } }

    /// One topic per day, rotating, so "Heute" shows something different each day
    public static func ofDay(_ dayKey: String) -> Topic {
        let n = DayKey.diffDays(dayKey, "2026-01-01")
        return all[((n % all.count) + all.count) % all.count]
    }
}
