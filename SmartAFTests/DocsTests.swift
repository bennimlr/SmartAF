import XCTest
@testable import SmartAF

final class DocsTests: XCTestCase {
    let feed = """
    <?xml version="1.0" encoding="UTF-8"?>
    <rss version="2.0" xmlns:dc="http://purl.org/dc/elements/1.1/"><channel><title>MediathekViewWeb</title>
    <item><title><![CDATA[Israel – Land der Gegensätze]]></title><link>https://example.org/a.m3u8</link>
    <description><![CDATA[Eine Reise durch das Land.]]></description><pubDate>Sun, 06 Dec 2026 18:45:00 GMT</pubDate>
    <category><![CDATA[Doku]]></category><dc:creator><![CDATA[ARTE.DE]]></dc:creator><duration>3120</duration>
    <websiteUrl>https://www.arte.tv/de/videos/1/</websiteUrl></item>
    <item><title><![CDATA[ARTE Journal - 06/12/2026]]></title><link>https://example.org/b.m3u8</link>
    <description>Nachrichten</description><pubDate>Sun, 06 Dec 2026 19:45:00 GMT</pubDate>
    <category>Info</category><dc:creator>ARTE.DE</dc:creator><duration>1800</duration><websiteUrl>https://www.arte.tv/de/videos/2/</websiteUrl></item>
    <item><title>Israel – Land der Gegensätze</title><link>https://example.org/c</link><description></description>
    <pubDate>Sat, 05 Dec 2026 10:00:00 GMT</pubDate><category>Doku</category><dc:creator>3Sat</dc:creator><duration>3120</duration>
    <websiteUrl>https://www.3sat.de/doku/1</websiteUrl></item>
    <item><title>Kurzbeitrag Israel</title><link>https://example.org/d</link><pubDate>Sat, 05 Dec 2026 10:00:00 GMT</pubDate>
    <dc:creator>ZDF</dc:creator><duration>300</duration><websiteUrl>https://www.zdf.de/1</websiteUrl></item>
    </channel></rss>
    """

    func testParseAndPick() {
        let docs = Docs.parse(Data(feed.utf8))
        XCTAssertEqual(docs.count, 4)
        XCTAssertEqual(docs[0].channel, "ARTE.DE")
        XCTAssertEqual(docs[0].minutes, 52)
        XCTAssertEqual(docs[0].page.absoluteString, "https://www.arte.tv/de/videos/1/")
        XCTAssertNotEqual(docs[0].published, .distantPast)
        let picked = Docs.pick(docs)
        XCTAssertEqual(picked.map(\.page.absoluteString), ["https://www.arte.tv/de/videos/1/"], "kein Journal, kein Kurzbeitrag, Doppeltes nur einmal")
    }

    func testSportIsNoDoc() {
        let d = Date()
        let url = URL(string: "https://tvthek.orf.at/1")!
        let sport = Docs.Doc(title: "Fußball Nations League Herren: Israel - Österreich, Highlights", topic: "Fußball: Nations League", channel: "ORF", summary: "", published: d, minutes: 89, page: url)
        let doc = Docs.Doc(title: "Israels Grenzen", topic: "auslandsjournal - die doku", channel: "ZDF", summary: "", published: d, minutes: 45, page: url)
        XCTAssertFalse(Docs.isDoc(sport))
        XCTAssertTrue(Docs.isDoc(doc))
    }

    func testFeedURLAndTerm() throws {
        let u = try XCTUnwrap(Docs.feedURL(term: "Israel")).absoluteString
        XCTAssertTrue(u.hasPrefix("https://mediathekviewweb.de/feed?query="))
        XCTAssertTrue(u.removingPercentEncoding?.contains("!orf") == true)
        XCTAssertTrue(u.removingPercentEncoding?.hasSuffix("Israel >25") == true)
        XCTAssertEqual(Docs.term(title: "Regierungsbildung stockt", countries: ["IL"]), Geo.byID["IL"]?.name)
        XCTAssertEqual(Docs.term(title: "Halbleiterfabrik eröffnet", countries: []), "Halbleiterfabrik")
    }
}
