import XCTest
@testable import SmartAF

final class PrimarySourcesTests: XCTestCase {
    func testBundledListIsComplete() {
        let all = PrimarySources.all
        XCTAssertGreaterThanOrEqual(all.count, 15)
        XCTAssertEqual(Set(all.map(\.id)).count, all.count)
        for s in all {
            XCTAssertNotNil(s.day, s.id)
            XCTAssertTrue(s.url.hasPrefix("https://"), s.id)
            XCTAssertFalse(s.url.contains("wikipedia"), "keine Wikipedia als Primärquelle: \(s.id)")
            XCTAssertLessThanOrEqual(s.excerpt.count, 125, "nur kurze Auszüge: \(s.id)")
            XCTAssertFalse(s.keywords.isEmpty, s.id)
        }
        XCTAssertTrue(all.contains { $0.kind == .foto && $0.image != nil })
    }

    func testAnniversariesTodayFirstThenNextDays() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = .current
        let dec7 = PrimarySources.parse("2026-12-07")!
        let list = PrimarySources.anniversaries(on: dec7, days: 3, calendar: cal)
        XCTAssertEqual(list.first?.id, "brandt-kniefall")
        XCTAssertEqual(list.map(\.id), ["brandt-kniefall", "fdr-infamy", "udhr"])
        XCTAssertTrue(PrimarySources.anniversaries(on: dec7, days: 0, calendar: cal).map(\.id) == ["brandt-kniefall"])
        XCTAssertEqual(PrimarySources.yearsAgo(list[0], now: dec7.addingTimeInterval(3600), calendar: cal), 56)
    }

    func testPackMatching() {
        let ids = PrimarySources.matches(title: "Kalter Krieg", text: "Teilung Europas · Berlin und die Mauer · Wettlauf ins All").map(\.id)
        XCTAssertFalse(ids.isEmpty)
        XCTAssertTrue(ids.contains("churchill-iron-curtain") || ids.contains("kennedy-berlin") || ids.contains("reagan-wall"))
        XCTAssertLessThanOrEqual(ids.count, 4)
        XCTAssertTrue(PrimarySources.matches(title: "Halbleiterherstellung", text: "Lithografie · Reinraum").isEmpty)
    }
}
