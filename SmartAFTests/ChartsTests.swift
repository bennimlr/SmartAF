import XCTest
@testable import SmartAF

final class ChartsTests: XCTestCase {
    func testBundledChartsUseKnownConcepts() {
        let labels = Set(Background.concepts.map(\.label))
        XCTAssertGreaterThanOrEqual(ExplainerCharts.all.count, 12)
        for c in ExplainerCharts.all { XCTAssertTrue(labels.contains(c.concept), "unbekannter Begriff: \(c.concept)") }
    }

    func testChartsForStory() {
        let c = ExplainerCharts.charts(title: "Inflation in Österreich steigt wieder", text: "Die Arbeitslosigkeit bleibt hoch")
        XCTAssertEqual(c.first?.concept, "Inflation")
        XCTAssertEqual(c.count, 2)
        XCTAssertTrue(ExplainerCharts.charts(title: "Fußball: Rapid gewinnt das Derby").isEmpty)
    }

    func testURLsWithCountries() throws {
        let c = ExplainerChart(concept: "Gesundheit", slug: "life-expectancy", title: "Lebenserwartung", world: false)
        let u = try XCTUnwrap(ExplainerCharts.imageURL(c, countries: ["AT", "DE"])).absoluteString
        XCTAssertTrue(u.hasPrefix("https://ourworldindata.org/grapher/life-expectancy.png?"))
        XCTAssertTrue(u.contains("country=Austria~Germany~World"))
        XCTAssertTrue(u.contains("imPreset=og"))
        let w = ExplainerChart(concept: "Klima", slug: "temperature-anomaly", title: "T", world: true)
        XCTAssertFalse(try XCTUnwrap(ExplainerCharts.pageURL(w, countries: ["AT"])).absoluteString.contains("country"))
    }
}
