import XCTest
@testable import SmartAF

final class EconCalendarTests: XCTestCase {
    func testBundledCalendarLoads() {
        let f = EconCalendar.file
        XCTAssertGreaterThanOrEqual(f.events.count, 60)
        XCTAssertFalse(f.asOf.isEmpty)
        XCTAssertTrue(f.events.allSatisfy { EconCalendar.moment($0) != nil }, "jedes Datum lesbar")
        XCTAssertTrue(f.events.allSatisfy { $0.url.hasPrefix("https://") })
        XCTAssertEqual(Set(f.events.filter { $0.kind == .zinsen }.map(\.source)),
                       ["Europäische Zentralbank", "Federal Reserve", "Bank of England", "Schweizerische Nationalbank"])
    }

    func testTimeIsConvertedFromSourceZone() {
        let fed = EconEvent(date: "2026-12-09", kind: .zinsen, title: "Fed", region: "US", source: "Fed", url: "https://x.org", time: "14:00", tz: "America/New_York")
        XCTAssertEqual(EconCalendar.localTime(fed, zone: TimeZone(identifier: "Europe/Vienna")!), "20:00")
        // Sommerzeit beginnt in den USA früher als in Europa: dann nur 5 Stunden Unterschied
        let march = EconEvent(date: "2027-03-17", kind: .zinsen, title: "Fed", region: "US", source: "Fed", url: "https://x.org", time: "14:00", tz: "America/New_York")
        XCTAssertEqual(EconCalendar.localTime(march, zone: TimeZone(identifier: "Europe/Vienna")!), "19:00")
        let noTime = EconEvent(date: "2026-12-17", kind: .inflation, title: "VPI", region: "AT", source: "Statistik Austria", url: "https://x.org")
        XCTAssertNil(EconCalendar.localTime(noTime))
    }

    func testUpcomingKeepsTodayAndSorts() {
        let a = EconEvent(date: "2026-12-10", kind: .inflation, title: "B", region: "US", source: "BLS", url: "https://x.org", time: "08:30", tz: "America/New_York")
        let b = EconEvent(date: "2026-12-10", kind: .zinsen, title: "A", region: "CH", source: "SNB", url: "https://x.org", time: "09:30", tz: "Europe/Zurich")
        let old = EconEvent(date: "2026-12-04", kind: .arbeit, title: "Alt", region: "US", source: "BLS", url: "https://x.org")
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Vienna")!
        let evening = EconCalendar.moment(b)!.addingTimeInterval(12 * 3600)   // gleicher Tag, später
        let list = EconCalendar.upcoming([a, old, b], now: evening, calendar: cal)
        XCTAssertEqual(list.map(\.title), ["A", "B"])
        XCTAssertEqual(EconCalendar.byDay(list, calendar: cal).count, 1)
    }

    func testExplainerFromLearningCatalog() {
        XCTAssertNotNil(EconCalendar.explainer(.zinsen))
        XCTAssertNotNil(EconCalendar.explainer(.inflation))
    }
}
