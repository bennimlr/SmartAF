import XCTest
@testable import SmartAF

final class ArchiveFindTests: XCTestCase {
    func testLinksForDate() throws {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Vienna")!
        let d = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 12)))
        let links = ArchiveFind.links(for: d, calendar: cal).map(\.url.absoluteString)
        XCTAssertEqual(links, [
            "https://www.nytimes.com/sitemap/2001/12/07/",
            "https://www.zeit.de/2001/49/index",
            "https://www.nytimes.com/sitemap/1976/12/07/",
            "https://www.zeit.de/1976/50/index",
            "https://anno.onb.ac.at/cgi-content/anno?aid=nfp&datum=19261207",
        ])
    }
}
