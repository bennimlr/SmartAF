import XCTest
@testable import SmartAF

/// Die Wortlisten liegen in `data/` und gelten für Mac und Android.
/// `data/testfaelle.json` enthält Beispiele, die beide Apps gleich einordnen müssen.
final class SharedDataTests: XCTestCase {
    struct Cases: Decodable {
        struct Case: Decodable { let text: String; let countries: [String]; let concepts: [String] }
        let cases: [Case]
    }

    func testListsAreLoaded() {
        XCTAssertEqual(Geo.countries.count, 38)
        XCTAssertEqual(Background.concepts.count, 27)
        XCTAssertFalse(Clusterer.stopwords.isEmpty)
        XCTAssertEqual(Background.countryTags["AT"], ["österreich", "wien"])
    }

    func testMonitorLayersNameKnownConcepts() {
        let labels = Set(Background.concepts.map(\.label))
        for (layer, concepts) in SharedData.themen.monitorLayers {
            XCTAssertNotNil(Monitor.Layer(rawValue: layer), "unbekannte Ebene \(layer)")
            for c in concepts { XCTAssertTrue(labels.contains(c), "\(layer): Begriff \(c) fehlt in themen.json") }
        }
        XCTAssertTrue(Monitor.Layer.konflikte.concepts.contains("Nahost"))
    }

    func testSharedCases() throws {
        let data = try SharedData.load("testfaelle", as: Cases.self)
        XCTAssertGreaterThanOrEqual(data.cases.count, 10)
        for c in data.cases {
            XCTAssertEqual(Set(Geo.countries(in: c.text)), Set(c.countries), "Länder: \(c.text)")
            XCTAssertEqual(Background.concepts(in: c.text).map(\.label), c.concepts, "Begriffe: \(c.text)")
        }
    }
}
