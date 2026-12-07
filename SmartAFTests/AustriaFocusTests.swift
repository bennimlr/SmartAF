import XCTest
@testable import SmartAF

final class AustriaFocusTests: XCTestCase {
    func testRowsConvertNumbersAndNulls() {
        let json = #"{"rows":[["02.12.2026", 5, null, "/aktuelles/pk/jahr_2026/pk1234", "x", "y", "Nationalrat beschließt Budget"]]}"#
        let rows = AustriaFocus.rows(Data(json.utf8))
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0][1], "5")
        XCTAssertEqual(rows[0][2], "")
    }

    func testPressItemsSortedNewestFirstWithAbsoluteLinks() {
        let rows = [
            ["01.12.2026", "", "", "/aktuelles/pk/jahr_2026/pk0001", "", "", "Älter"],
            ["05.12.2026", "", "", "https://www.parlament.gv.at/aktuelles/pk/jahr_2026/pk0002", "", "", "Neuer"],
            ["03.12.2026", "", "", "", "", "", "Ohne Link"],
        ]
        let items = AustriaFocus.pressItems(rows)
        XCTAssertEqual(items.map(\.title), ["Neuer", "Älter"])
        XCTAssertEqual(items[1].url.absoluteString, "https://www.parlament.gv.at/aktuelles/pk/jahr_2026/pk0001")
    }

    func testDecisionItemsNeedTitleAndLink() {
        var r = Array(repeating: "", count: 15)
        r[4] = "2026-11-20T00:00:00"; r[6] = "Bundesgesetz über X"; r[14] = "/gegenstand/XXVIII/I/100"
        var noTitle = r; noTitle[6] = ""
        let items = AustriaFocus.decisionItems([r, noTitle, ["zu kurz"]])
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].url.absoluteString, "https://www.parlament.gv.at/gegenstand/XXVIII/I/100")
        XCTAssertNotNil(items[0].date)
    }

    func testParseDateFormats() {
        let cal = Calendar(identifier: .gregorian)
        var c = cal; c.timeZone = TimeZone(identifier: "Europe/Vienna")!
        let d = AustriaFocus.parseDate("07.12.2026")
        XCTAssertEqual(d.map { c.component(.day, from: $0) }, 7)
        XCTAssertNotNil(AustriaFocus.parseDate("2026-12-07"))
        XCTAssertNil(AustriaFocus.parseDate("kein Datum"))
    }

    func testDuplicateTitlesShownOnce() {
        func row(_ title: String, _ link: String) -> [String] {
            var r = Array(repeating: "", count: 15); r[4] = "17.11.2026"; r[6] = title; r[14] = link; return r
        }
        let items = AustriaFocus.decisionItems([row("KommAustria-Gesetz", "/a"), row("KommAustria-Gesetz", "/b"), row("Normverbrauchsabgabegesetz", "/c")])
        XCTAssertEqual(items.map(\.title), ["KommAustria-Gesetz", "Normverbrauchsabgabegesetz"])
    }
}
