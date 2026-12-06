import XCTest

/// Klickt wirklich auf den Zurück-Knopf, so wie Benni es tut.
final class BackButtonUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testBackFromStoryOpenedOnTodayReturnsToToday() {
        let app = XCUIApplication()
        app.launchArguments = ["-tab", "heute"]
        app.launch()
        let card = app.buttons.matching(identifier: "heute-meldung").firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 60), "Top-Meldungen auf Heute geladen")
        card.click()
        let back = app.buttons["zurueck"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 10), "Meldung offen, Zurück-Knopf da")
        back.click()
        XCTAssertTrue(card.waitForExistence(timeout: 10), "wieder auf Heute")
        XCTAssertFalse(app.buttons["zurueck"].exists, "Meldung geschlossen")
    }

    func testBackFromStoryInNewsList() {
        let app = XCUIApplication()
        app.launchArguments = ["-tab", "news", "-openTop", "YES"]
        app.launch()
        let back = app.buttons["zurueck"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 60), "Meldung offen")
        back.click()
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: back)
        waitForExpectations(timeout: 10)
    }
}
