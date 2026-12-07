import XCTest
@testable import SmartAF

final class OutletFilterTests: XCTestCase {
    private func article(_ id: String, outlet: String) -> Article {
        Article(id: id, title: "Titel \(id)", summary: "", link: URL(string: "https://example.org/\(id)")!, published: .now, imageURL: nil,
                feedID: outlet + "-feed", outletID: outlet, topic: .politik, language: "de", scope: nil)
    }

    func testFilterKeepsStoriesWithThatOutlet() {
        let s = Story(id: "s", articles: [article("1", outlet: "orf"), article("2", outlet: "derstandard")])
        var f = NewsFilter()
        XCTAssertTrue(f.isEmpty)
        f.outlet = "derstandard"
        XCTAssertFalse(f.isEmpty)
        XCTAssertTrue(Desk.matches(s, info: nil, filter: f))
        f.outlet = "nyt"
        XCTAssertFalse(Desk.matches(s, info: nil, filter: f))
    }

    func testChosenOutletLeads() {
        let s = Story(id: "s", articles: [article("1", outlet: "orf"), article("2", outlet: "derstandard"), article("3", outlet: "orf")])
        let led = Desk.leading(s, outlet: "derstandard")
        XCTAssertEqual(led.id, "s")
        XCTAssertEqual(led.lead.outletID, "derstandard")
        XCTAssertEqual(led.articles.count, 3)
        XCTAssertEqual(Desk.leading(s, outlet: nil).lead.id, "1")
        XCTAssertEqual(Desk.leading(s, outlet: "nyt").lead.id, "1")
    }
}
