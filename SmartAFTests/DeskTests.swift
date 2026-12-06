import XCTest
@testable import SmartAF

final class DeskTests: XCTestCase {
    func testDetectsCountries() {
        XCTAssertEqual(Set(Geo.countries(in: "Selenskyj trifft Trump in Washington")), ["UA", "US"])
        XCTAssertEqual(Geo.countries(in: "Nationalrat beschließt Budget, Kickl kritisiert"), ["AT"])
        XCTAssertTrue(Geo.countries(in: "Neue Studie zu Kaffee").isEmpty)
        // „Wien“ nur am Wortanfang, nicht in „Bewienerung“
        XCTAssertTrue(Geo.countries(in: "Eine Bewienerung").isEmpty)
    }

    func testLeaningBuckets() {
        XCTAssertEqual(LeaningBucket(-0.67), .links)
        XCTAssertEqual(LeaningBucket(-0.33), .mitteLinks)
        XCTAssertEqual(LeaningBucket(0), .mitte)
        XCTAssertEqual(LeaningBucket(0.25), .mitteRechts)
        XCTAssertEqual(LeaningBucket(0.67), .rechts)
    }

    private func article(_ title: String, _ outlet: String, topic: Topic = .allgemein, hoursAgo: Double = 1) -> Article {
        Article(id: "https://\(outlet).example/\(abs(title.hashValue))", title: title, summary: "", link: URL(string: "https://x")!,
                published: Date().addingTimeInterval(-hoursAgo * 3600), imageURL: nil,
                feedID: outlet, outletID: outlet, topic: topic, language: "de", scope: nil)
    }

    func testRankingPrefersWidelyCoveredFreshStories() {
        let wide = Story(id: "a", articles: ["orf", "derstandard", "diepresse"].map { article("Budget beschlossen", $0) })
        let single = Story(id: "b", articles: [article("Kleine Meldung", "orf")])
        let old = Story(id: "c", articles: ["orf", "derstandard", "diepresse"].map { article("Alt", $0, hoursAgo: 40) })
        let now = Date()
        XCTAssertGreaterThan(Desk.score(wide, now: now), Desk.score(single, now: now))
        XCTAssertGreaterThan(Desk.score(single, now: now), Desk.score(old, now: now))
    }

    func testFilterByTopicAndCountry() {
        let s = Story(id: "a", articles: [article("Wien: Budget", "orf", topic: .politik)])
        let info = StoryInfo(countries: ["AT"])
        XCTAssertTrue(Desk.matches(s, info: info, filter: NewsFilter(topic: .politik)))
        XCTAssertFalse(Desk.matches(s, info: info, filter: NewsFilter(topic: .kultur)))
        XCTAssertTrue(Desk.matches(s, info: info, filter: NewsFilter(region: .europa)))
        XCTAssertFalse(Desk.matches(s, info: info, filter: NewsFilter(country: "US")))
    }

    func testPerspectivesFindOtherSide() throws {
        let catalog = try Catalog.load()
        // taz (links) und WELT (Mitte-rechts) berichten getrennt über dasselbe Thema
        let left = Story(id: "l", articles: [article("Bundestag streitet über Rentenreform und Rentenniveau", "taz")])
        let right = Story(id: "r", articles: [article("Rentenreform: Streit im Bundestag über das Rentenniveau", "welt", hoursAgo: 2)])
        let p = Desk.perspectives(for: left, in: [left, right], catalog: catalog)
        XCTAssertEqual(p[.links]?.first?.outletID, "taz")
        XCTAssertEqual(p[LeaningBucket(catalog.outlet("welt")!.leaning!.value)]?.first?.outletID, "welt")
    }
}

final class GeoTests: XCTestCase {
    func testHyphenAndMultiWord() {
        XCTAssertEqual(Set(Geo.countries(in: "US-Präsident trifft EU-Kommission")), ["EU", "US"])
        XCTAssertEqual(Geo.countries(in: "Statement from the White House"), ["US"])
        XCTAssertTrue(Geo.countries(in: "Tell us about it").isEmpty, "englisches „us“ ist nicht USA")
        XCTAssertEqual(Geo.countries(in: "The U.S. economy"), ["US"])
    }

    func testFastEnough() {
        let text = String(repeating: "Selenskyj trifft Trump in Washington, danach Gespräche in Wien und Berlin über die Ukraine. ", count: 40)
        let start = Date()
        for _ in 0..<1500 { _ = Geo.countries(in: text) }
        XCTAssertLessThan(Date().timeIntervalSince(start), 10.0, "1500 Meldungen müssen in wenigen Sekunden eingeordnet sein")
    }
}
