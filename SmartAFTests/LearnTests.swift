import XCTest
@testable import SmartAF

final class LearnTests: XCTestCase {
    func testCatalogLoadsAndIsClean() throws {
        let c = try LearningCatalog.load()
        XCTAssertEqual(c.categories.count, 12)
        XCTAssertTrue(c.categories.allSatisfy { $0.resources.count >= 8 }, "jede Kategorie braucht genug Material")
        let all = c.allResources
        XCTAssertGreaterThan(all.count, 150)
        XCTAssertEqual(Set(all.map(\.id)).count, all.count)
        for r in all {
            XCTAssertEqual(r.url.scheme, "https", r.id)
            XCTAssertFalse(r.url.host()?.contains("wikipedia") ?? false, "Wikipedia nur als Notlösung: \(r.id)")
            if r.kind == .podcast { XCTAssertNotNil(r.feed, "Podcast ohne Feed: \(r.id)") }
        }
        XCTAssertEqual(c.onThisDay.count, 3)
    }

    func testSearchFindsAcrossCategories() throws {
        let c = try LearningCatalog.load()
        XCTAssertTrue(c.search("rom").contains { $0.url.absoluteString.contains("ancient-Rome") })
        XCTAssertFalse(c.search("statistik").isEmpty)
        XCTAssertTrue(c.search("").isEmpty)
    }

    func testDailyIsStableForADay() throws {
        let c = try LearningCatalog.load()
        let d = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(c.daily(5, date: d), c.daily(5, date: d.addingTimeInterval(3600)))
        XCTAssertEqual(c.daily(5, date: d).count, 5)
    }

    func testRelatedFindsBackground() throws {
        let c = try LearningCatalog.load()
        let a = Article(id: "x", title: "Ukraine: Neue Gespräche über Waffenruhe", summary: "", link: URL(string: "https://x")!, published: .now,
                        imageURL: nil, feedID: "f", outletID: "orf", topic: .politik, language: "de", scope: nil)
        let related = Background.matches(for: Story(id: "s", articles: [a]), countries: ["UA"], catalog: c)
        XCTAssertTrue(related.contains { $0.resource.tags.contains("ukraine") })
    }

    func testBackgroundMatchesTopics() throws {
        let c = try LearningCatalog.load()
        let zins = Background.matches(title: "EZB senkt den Leitzins erneut", catalog: c)
        XCTAssertFalse(zins.isEmpty)
        XCTAssertTrue(zins.first!.resource.tags.contains { ["zinsen", "ezb", "geld"].contains($0) }, "\(zins.map(\.resource.title))")
        XCTAssertEqual(zins.first?.reason, "Zinsen & Notenbanken")

        let klima = Background.matches(title: "Weltklimakonferenz: Einigung auf weniger CO2-Emissionen", catalog: c)
        XCTAssertTrue(klima.contains { $0.resource.tags.contains("klima") })

        let ki = Background.matches(title: "Neue KI-Regeln der EU treten in Kraft", catalog: c)
        XCTAssertTrue(ki.contains { $0.resource.tags.contains("ki") || $0.resource.tags.contains("ai") })
        XCTAssertTrue(ki.contains { $0.resource.tags.contains("eu") })

        // Ganze Wörter: „aid“ ist nicht „AI“, „war“ (deutsch) ist kein Krieg
        XCTAssertTrue(Background.concepts(in: "Foreign aid package").allSatisfy { $0.label != "Künstliche Intelligenz" })
        XCTAssertTrue(Background.concepts(in: "Es war ein ruhiger Tag").isEmpty)

        // Höchstens zwei Quellen derselben Stelle, nie mehr als das Limit
        let many = Background.matches(title: "Wahl in Österreich: Regierung und Parlament", countries: ["AT"], catalog: c, limit: 5)
        XCTAssertLessThanOrEqual(many.count, 5)
        XCTAssertTrue(Dictionary(grouping: many, by: \.resource.source).values.allSatisfy { $0.count <= 2 })
    }

    func testPodcastEpisodesAndToday() {
        let rss = """
        <rss xmlns:podcast="https://podcastindex.org/namespace/1.0"><channel><title>Kalenderblatt</title>
        <item><title>6. Dezember 1917: Finnland erklärt Unabhängigkeit</title><pubDate>Sun, 06 Dec 2026 05:00:00 +0100</pubDate>
          <enclosure url="https://cdn.example/a.mp3" type="audio/mpeg" length="1"/>
          <podcast:transcript url="https://cdn.example/a.vtt" type="text/vtt"/></item>
        <item><title>5. Dezember</title><pubDate>Sat, 05 Dec 2026 05:00:00 +0100</pubDate>
          <enclosure url="https://cdn.example/b.mp3" type="audio/mpeg" length="1"/></item>
        </channel></rss>
        """
        let eps = PodcastLoader.episodes(from: FeedParser.parse(Data(rss.utf8)))
        XCTAssertEqual(eps.count, 2)
        XCTAssertEqual(eps[0].audio?.absoluteString, "https://cdn.example/a.mp3")
        XCTAssertEqual(eps[0].transcript?.absoluteString, "https://cdn.example/a.vtt")
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Vienna")!
        let now = FeedParser.date("Sun, 06 Dec 2026 12:00:00 +0100")!
        XCTAssertEqual(PodcastLoader.today(eps, now: now, calendar: cal)?.title, "6. Dezember 1917: Finnland erklärt Unabhängigkeit")
        let t = eps[0].target(show: "DLF")
        XCTAssertEqual(t?.kind, .audio)
        XCTAssertEqual(t?.transcriptURL?.pathExtension, "vtt")
    }

    func testLookupURL() {
        XCTAssertEqual(Lookup(name: "bpb", url: "https://www.bpb.de/suche/?term={q}").url(for: "Österreich")?.absoluteString,
                       "https://www.bpb.de/suche/?term=%C3%96sterreich")
    }

    func testFeedKindGuess() {
        XCTAssertEqual(ReaderTarget.guessKind(URL(string: "https://www.geschichte.fm/feed/mp3/")!), .feed)
        XCTAssertEqual(ReaderTarget.guessKind(URL(string: "https://feeds.br.de/das-kalenderblatt/feed.xml")!), .feed)
    }
}
