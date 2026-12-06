import XCTest
@testable import SmartAF

final class PaletteTests: XCTestCase {
    func testEmptyQueryShowsAllTabs() {
        XCTAssertEqual(PaletteCommand.filter(PaletteCommand.all, query: "").map(\.id),
                       ["open-heute", "open-news", "open-lernen", "open-bibliothek", "open-monitor"])
    }

    func testFilterIgnoresCaseAndUmlauts() {
        XCTAssertEqual(PaletteCommand.filter(PaletteCommand.all, query: "  BIBLIO ").map(\.id), ["open-bibliothek"])
        XCTAssertEqual(PaletteCommand.filter(PaletteCommand.all, query: "lérnen").map(\.id), ["open-lernen"])
        XCTAssertTrue(PaletteCommand.filter(PaletteCommand.all, query: "xyz").isEmpty)
    }

    func testRunOpensTabAndClosesPalette() {
        let model = AppModel()
        model.showPalette = true
        model.run(PaletteCommand.all[1])
        XCTAssertEqual(model.tab, .news)
        XCTAssertFalse(model.showPalette)
    }

    func testGreeting() {
        XCTAssertEqual(Greeting.text(hour: 7), "Guten Morgen")
        XCTAssertEqual(Greeting.text(hour: 13), "Guten Tag")
        XCTAssertEqual(Greeting.text(hour: 20), "Guten Abend")
        XCTAssertEqual(Greeting.text(hour: 2), "Gute Nacht")
    }

    func testDateLineIsGerman() {
        var c = DateComponents(); c.year = 2026; c.month = 12; c.day = 6; c.hour = 12
        let d = Calendar(identifier: .gregorian).date(from: c)!
        XCTAssertEqual(Greeting.dateLine(d), "Sonntag, 6. Dezember")
    }
}
