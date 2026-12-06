import XCTest
@testable import SmartAF

@MainActor
final class StatsTests: XCTestCase {
    private func entry(_ source: String?, done: Bool = false, daysAgo: Double = 0, kind: String = "article") -> History.Entry {
        History.Entry(progress: done ? 1 : 0.3, done: done, position: nil, last: .now.addingTimeInterval(-daysAgo * 86400), kind: kind, source: source)
    }

    func testCountsOutletsLeaningAndSuggestsOtherSide() throws {
        let c = try Catalog.load()
        let entries: [String: History.Entry] = [
            "https://www.derstandard.at/a": entry("Der Standard", done: true),
            "https://www.derstandard.at/b": entry("Der Standard"),
            "https://www.zeit.de/c": entry("ZEIT"),
            "https://www.theguardian.com/d": entry(nil),            // nur über die Adresse erkannt
            "https://orf.at/e": entry("ORF"),                       // ohne Bewertung
            "https://youtu.be/x": entry("Terra X", kind: "video"),
            "https://old.example/f": entry("Der Standard", daysAgo: 40),
            "https://feed.example/rss": entry("Feed", kind: "feed"),
        ]
        let s = ReadingStats.compute(entries: entries, catalog: c, since: .now.addingTimeInterval(-30 * 86400))
        XCTAssertEqual(s.total, 6, "alter Eintrag und Feed zählen nicht")
        XCTAssertEqual(s.finished, 1)
        XCTAssertEqual(s.byKind[.video], 1)
        XCTAssertEqual(s.outlets.first?.outlet?.id, "derstandard")
        XCTAssertEqual(s.outlets.first?.count, 2)
        XCTAssertTrue(s.outlets.contains { $0.outlet?.id == "guardian" }, "Guardian über theguardian.com erkannt")
        XCTAssertEqual(s.rated, 4)
        XCTAssertEqual(s.buckets[.mitteLinks], 3)
        XCTAssertEqual(s.buckets[.links], 1)
        XCTAssertEqual(s.unrated, 1, "ORF ohne Ausrichtung")
        XCTAssertLessThan(s.averageLeaning ?? 0, 0)
        XCTAssertTrue(s.underrepresented.contains(.mitteRechts))
        let sugg = s.suggestions(catalog: c)
        XCTAssertFalse(sugg.isEmpty)
        XCTAssertTrue(sugg.allSatisfy { o in
            guard let l = o.leaning else { return false }
            return LeaningBucket(l.value) != .mitteLinks && o.type != "tabloid"
        })
        XCTAssertFalse(sugg.contains { $0.id == "derstandard" })
    }

    func testEmpty() throws {
        let s = ReadingStats.compute(entries: [:], catalog: try Catalog.load())
        XCTAssertEqual(s.total, 0)
        XCTAssertNil(s.averageLeaning)
        XCTAssertTrue(s.underrepresented.isEmpty)
    }
}
