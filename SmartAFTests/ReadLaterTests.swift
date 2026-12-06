import XCTest
@testable import SmartAF

final class ReadLaterTests: XCTestCase {
    func testLinkRoundTrip() throws {
        let page = URL(string: "https://www.nzz.ch/international/wahl-in-chile-ld.123?x=1&y=2")!
        let link = try XCTUnwrap(ReadLater.link(for: page, title: "Wahl in Chile: Ergebnis & Analyse"))
        XCTAssertEqual(link.scheme, "smartaf")
        let t = try XCTUnwrap(ReadLater.parse(link))
        XCTAssertEqual(t.url, page, "Abfrage-Parameter bleiben erhalten")
        XCTAssertEqual(t.title, "Wahl in Chile: Ergebnis & Analyse")
        XCTAssertEqual(t.source, "nzz.ch")
    }

    func testKindsAndRejects() throws {
        XCTAssertEqual(ReadLater.parse(ReadLater.link(for: URL(string: "https://example.org/report.pdf")!, title: nil)!)?.kind, .pdf)
        XCTAssertEqual(ReadLater.parse(ReadLater.link(for: URL(string: "https://www.youtube.com/watch?v=abc")!, title: "V")!)?.kind, .video)
        let noTitle = ReadLater.parse(ReadLater.link(for: URL(string: "https://orf.at/stories/1")!, title: nil)!)
        XCTAssertEqual(noTitle?.title, "orf.at")
        XCTAssertNil(ReadLater.parse(URL(string: "smartaf://save?url=file:///etc/passwd")!), "nur http(s)")
        XCTAssertNil(ReadLater.parse(URL(string: "smartaf://other?url=https://x.org")!))
        XCTAssertNil(ReadLater.parse(URL(string: "https://x.org")!))
        XCTAssertEqual(ReadLater.parse(ReadLater.link(for: URL(string: "https://a.org/?q=1+2")!, title: "A=B & C")!)?.title, "A=B & C")
        XCTAssertEqual(ReadLater.parse(ReadLater.link(for: URL(string: "https://a.org/?q=1+2")!, title: nil)!)?.url.absoluteString, "https://a.org/?q=1+2")
    }
}
