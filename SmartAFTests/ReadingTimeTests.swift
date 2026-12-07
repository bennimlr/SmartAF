import XCTest
@testable import SmartAF

final class ReadingTimeTests: XCTestCase {
    func testCountsParagraphWordsOnly() {
        let para = "<p>" + Array(repeating: "Wort", count: 300).joined(separator: " ") + "</p>"
        let html = """
        <html><head><script>var a = "<p>nicht zählen nicht zählen nicht zählen nicht zählen</p>";</script></head><body>
        <nav><p>Menü Menü Menü Menü Menü Menü Menü Menü Menü Menü</p></nav>
        \(para)
        <p>Foto: Agentur</p>
        <p class="x">Noch ein <b>richtiger</b> Absatz mit genau zehn Wörtern hier drin.</p>
        <footer><p>Impressum Datenschutz Kontakt Impressum Datenschutz Kontakt Impressum Datenschutz</p></footer>
        </body></html>
        """
        XCTAssertEqual(ReadingTime.words(inHTML: html), 310)
        XCTAssertEqual(ReadingTime.minutes(words: 310), 1)
        XCTAssertEqual(ReadingTime.minutes(words: 2200), 10)
        XCTAssertNil(ReadingTime.minutes(words: 90), "Teaser hinter der Bezahlschranke: keine Lesezeit")
    }

    func testLengthBuckets() {
        XCTAssertTrue(ReadingTime.Length.kurz.contains(3))
        XCTAssertTrue(ReadingTime.Length.mittel.contains(4))
        XCTAssertTrue(ReadingTime.Length.mittel.contains(10))
        XCTAssertTrue(ReadingTime.Length.lang.contains(11))
        XCTAssertFalse(ReadingTime.Length.kurz.contains(5))
    }

    @MainActor func testStoreRemembersMeasurements() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("lesezeit-\(UUID().uuidString).json")
        try JSONEncoder().encode(["https://a.org/1": 7, "https://a.org/2": 0]).write(to: file)
        let store = ReadingTimeStore(file: file)
        XCTAssertEqual(store.value(URL(string: "https://a.org/1")!), 7)
        XCTAssertNil(store.value(URL(string: "https://a.org/2")!))
        XCTAssertTrue(store.measured(URL(string: "https://a.org/2")!))
        XCTAssertFalse(store.measured(URL(string: "https://a.org/3")!))
    }
}
