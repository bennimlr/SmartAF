import XCTest
@testable import SmartAF

final class NewsTests: XCTestCase {
    let rss = """
    <?xml version="1.0" encoding="UTF-8"?>
    <rss version="2.0" xmlns:media="http://search.yahoo.com/mrss/">
    <channel><title>Kanal</title><link>https://example.org</link>
    <item>
      <title><![CDATA[Regierung beschließt Budget &amp; Reform]]></title>
      <link>https://example.org/a?utm_source=rss&amp;id=7</link>
      <description><![CDATA[<p><img src="https://example.org/bild.jpg"/>Der <b>Nationalrat</b> hat …</p>]]></description>
      <pubDate>Sun, 06 Dec 2026 10:15:00 +0100</pubDate>
    </item>
    <item>
      <title>Zweite Meldung</title>
      <link>https://example.org/b</link>
      <media:content url="https://example.org/b.jpg" medium="image"/>
      <pubDate>Sun, 06 Dec 2026 09:00:00 GMT</pubDate>
    </item>
    </channel></rss>
    """

    let atom = """
    <?xml version="1.0" encoding="utf-8"?>
    <feed xmlns="http://www.w3.org/2005/Atom">
      <title>Atom</title>
      <entry>
        <title>Quantum result</title>
        <link rel="alternate" href="https://example.com/q"/>
        <link rel="enclosure" href="https://example.com/q.mp3"/>
        <published>2026-12-05T18:30:00Z</published>
        <summary>Short text</summary>
      </entry>
    </feed>
    """

    let rdf = """
    <?xml version="1.0"?>
    <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#" xmlns="http://purl.org/rss/1.0/" xmlns:dc="http://purl.org/dc/elements/1.1/">
      <channel><title>DW</title></channel>
      <item><title>DW Meldung</title><link>https://dw.com/x</link><dc:date>2026-12-06T08:00:00Z</dc:date></item>
    </rdf:RDF>
    """

    func testParsesRSS() {
        let e = FeedParser.parse(Data(rss.utf8))
        XCTAssertEqual(e.count, 2)
        XCTAssertTrue(e[0].title.hasPrefix("Regierung beschließt Budget"))
        XCTAssertEqual(e[0].image, "https://example.org/bild.jpg")
        XCTAssertEqual(e[1].image, "https://example.org/b.jpg")
        XCTAssertNotNil(e[0].date)
        XCTAssertEqual(Plain.plain(e[0].summary), "Der Nationalrat hat …")
        XCTAssertEqual(Plain.plain(e[0].title), "Regierung beschließt Budget & Reform")
    }

    func testParsesAtomAndRDF() {
        let a = FeedParser.parse(Data(atom.utf8))
        XCTAssertEqual(a.first?.link, "https://example.com/q")
        XCTAssertNotNil(a.first?.date)
        let r = FeedParser.parse(Data(rdf.utf8))
        XCTAssertEqual(r.first?.title, "DW Meldung")
        XCTAssertNotNil(r.first?.date)
    }

    func testCanonicalDropsTracking() {
        XCTAssertEqual(Plain.canonical("http://example.org/a?utm_source=rss&id=7#top"), "https://example.org/a?id=7")
    }

    func testArticlesDropOldAndKeepRecent() {
        let feed = Feed(id: "f", name: "F", outlet: "orf", url: URL(string: "https://x")!, topic: .politik, language: "de", scope: nil, paid: nil)
        let now = FeedParser.date("Sun, 06 Dec 2026 12:00:00 GMT")!
        let list = FeedLoader.articles(from: FeedParser.parse(Data(rss.utf8)), feed: feed, now: now, maxAge: 3600 * 24)
        XCTAssertEqual(list.count, 2)
        XCTAssertEqual(list[0].id, "https://example.org/a?id=7")
        let old = FeedLoader.articles(from: FeedParser.parse(Data(rss.utf8)), feed: feed, now: now.addingTimeInterval(86400 * 5), maxAge: 3600 * 24)
        XCTAssertTrue(old.isEmpty)
    }

    private func article(_ title: String, _ outlet: String, hoursAgo: Double = 1, link: String? = nil) -> Article {
        Article(id: link ?? "https://\(outlet).example/\(title.hashValue)", title: title, summary: "", link: URL(string: "https://x")!,
                published: Date(timeIntervalSince1970: 1_800_000_000 - hoursAgo * 3600), imageURL: nil,
                feedID: outlet, outletID: outlet, topic: .allgemein, language: "de", scope: nil)
    }

    func testClustersSameEventAcrossOutlets() {
        let list = [
            article("Selenskyj trifft Trump in Washington zu Gesprächen über Waffenruhe", "orf"),
            article("Selenskyjs Treffen mit Trump: Gespräche über Waffenruhe in Washington", "derstandard"),
            article("Waffenruhe: Trump empfängt Selenskyj in Washington", "diepresse", hoursAgo: 3),
            article("Neue Studie: Kaffee senkt Risiko für Herzkrankheiten", "spektrum"),
            article("Budget 2027: Nationalrat beschließt Sparpaket", "orf"),
        ]
        let stories = Clusterer.stories(from: list, trust: { ["orf": 66, "derstandard": 63, "diepresse": 62][$0] ?? 0 })
        XCTAssertEqual(stories.count, 3)
        let big = stories.first { $0.articles.count == 3 }
        XCTAssertNotNil(big)
        XCTAssertEqual(big?.lead.outletID, "orf", "Hauptbericht kommt vom vertrauenswürdigsten Medium")
        XCTAssertEqual(big?.outletIDs.count, 3)
    }

    func testSameLinkOnlyOnce() {
        let a = article("FT: Markets rally", "ft", link: "https://ft.com/x")
        let b = article("FT: Markets rally", "ft", link: "https://ft.com/x")
        XCTAssertEqual(Clusterer.stories(from: [a, b]).count, 1)
        XCTAssertEqual(Clusterer.stories(from: [a, b]).first?.articles.count, 1)
    }

    func testFarApartEventsStaySeparate() {
        let a = article("Erdbeben in Japan erschüttert Region Tokio", "orf", hoursAgo: 1)
        let b = article("Erdbeben in Japan erschüttert Region Tokio", "zeit", hoursAgo: 100)
        XCTAssertEqual(Clusterer.stories(from: [a, b]).count, 2)
    }

    func testGoogleNewsTitlesLoseOutletSuffix() {
        let rss = """
        <rss><channel><item><title>Oil prices rise as talks stall - Reuters</title><link>https://news.google.com/rss/articles/abc</link>
        <description>&lt;a href="x"&gt;Oil&lt;/a&gt;</description><pubDate>Sun, 06 Dec 2026 11:00:00 GMT</pubDate></item></channel></rss>
        """
        let feed = Feed(id: "r", name: "Reuters", outlet: "reuters", url: URL(string: "https://news.google.com/rss/search?q=site:reuters.com")!, topic: .wirtschaft, language: "en", scope: nil, paid: nil)
        let now = FeedParser.date("Sun, 06 Dec 2026 12:00:00 GMT")!
        let list = FeedLoader.articles(from: FeedParser.parse(Data(rss.utf8)), feed: feed, now: now, maxAge: 86400)
        XCTAssertEqual(list.first?.title, "Oil prices rise as talks stall")
        XCTAssertEqual(list.first?.summary, "")
    }

    func testPortfolioHasMajorOutlets() throws {
        let c = try Catalog.load()
        for id in ["ft", "economist", "guardian", "reuters", "yahoofinance", "bloomberg", "nzz", "lemonde", "politico"] {
            XCTAssertTrue(c.feeds.contains { $0.outlet == id }, "Kein Feed für \(id)")
        }
        XCTAssertGreaterThan(c.feeds.count, 110)
    }

    func testCatalogIsConsistent() throws {
        let c = try Catalog.load()
        XCTAssertGreaterThan(c.feeds.count, 50)
        XCTAssertEqual(Set(c.feeds.map(\.id)).count, c.feeds.count, "Feed-IDs sind eindeutig")
        for f in c.feeds {
            XCTAssertNotNil(c.outlet(f.outlet), "\(f.id) verweist auf unbekanntes Medium \(f.outlet)")
            XCTAssertEqual(f.url.scheme, "https", f.id)
        }
        for o in c.outlets.values {
            if let b = o.leaning?.basis { XCTAssertNotNil(c.basis[b], "Beleg \(b) fehlt") }
            if let b = o.survey?.basis { XCTAssertNotNil(c.basis[b], "Beleg \(b) fehlt") }
        }
        // Für „andere Perspektiven“ braucht es Medien links und rechts der Mitte
        let leanings = Set(c.feeds.compactMap { c.outlet($0.outlet)?.leaning?.value })
        XCTAssertTrue(leanings.contains { $0 <= -0.3 })
        XCTAssertTrue(leanings.contains { $0 >= 0.3 })
    }
}
