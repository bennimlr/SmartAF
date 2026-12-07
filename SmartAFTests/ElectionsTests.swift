import XCTest
@testable import SmartAF

final class ElectionsTests: XCTestCase {
    func testBundledCalendarLoads() {
        XCTAssertFalse(Elections.file.elections.isEmpty)
        XCTAssertEqual(Elections.file.source, "IFES ElectionGuide")
        XCTAssertTrue(Elections.file.elections.allSatisfy { Elections.parse($0.date) != nil && $0.country.count == 2 })
    }

    func testUpcomingSortedAndFromToday() {
        let list = [Election(date: "2027-04-18", tentative: true, country: "FR", bodies: ["Präsidentschaft"]),
                    Election(date: "2026-12-01", tentative: false, country: "XX", bodies: ["Alt"]),
                    Election(date: "2027-03-07", tentative: false, country: "EE", bodies: ["Parlament"])]
        let now = Elections.parse("2026-12-07")!
        XCTAssertEqual(Elections.upcoming(list, now: now).map(\.country), ["EE", "FR"])
    }

    func testNamesAndLookups() {
        let e = Election(date: "2027-04-18", tentative: true, country: "FR", bodies: ["Präsidentschaft"])
        XCTAssertEqual(e.countryName, "Frankreich")
        XCTAssertTrue(Elections.dayText(e).hasPrefix("ca. "))
        let urls = Elections.lookups(e).map(\.url.absoluteString)
        XCTAssertTrue(urls.contains { $0.contains("britannica.com") && $0.contains("France") })
        XCTAssertTrue(urls.contains { $0.contains("bpb.de") && $0.contains("Wahl%20Frankreich") })
    }
}
