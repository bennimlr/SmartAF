import XCTest
@testable import SmartAF

struct FakeClassifier: TopicClassifier {
    var isAvailable: Bool { get async { true } }
    func classify(title: String, summary: String) async -> Topic? {
        title.contains("DAX") ? .wirtschaft : (title.contains("Fußball") ? .allgemein : .politik)
    }
}

struct UnavailableClassifier: TopicClassifier {
    var isAvailable: Bool { get async { false } }
    func classify(title: String, summary: String) async -> Topic? { XCTFail("darf nicht aufgerufen werden"); return nil }
}

@MainActor
final class SorterTests: XCTestCase {
    func story(_ title: String, topic: Topic = .allgemein) -> Story {
        Story(id: title, articles: [Article(id: "https://x/\(title)", title: title, summary: "", link: URL(string: "https://x")!, published: .now,
                                            imageURL: nil, feedID: "f", outletID: "orf", topic: topic, language: "de", scope: nil)])
    }

    func testSortsOnlyUntopicedAndCaches() async {
        let d = UserDefaults(suiteName: UUID().uuidString)!
        let sorter = TopicSorter(classifier: FakeClassifier(), defaults: d)
        let result = await sorter.sort([story("DAX auf Rekord"), story("Wahl in Wien"), story("Fußball: Rapid gewinnt"), story("Schon sortiert", topic: .kultur)])
        XCTAssertEqual(result["DAX auf Rekord"], .wirtschaft)
        XCTAssertEqual(result["Wahl in Wien"], .politik)
        XCTAssertNil(result["Fußball: Rapid gewinnt"], "Sport bleibt Allgemein")
        XCTAssertNil(result["Schon sortiert"])
        XCTAssertEqual(sorter.topic(for: story("DAX auf Rekord")), .wirtschaft)
        // Zweiter Durchgang: alles schon im Speicher, nichts Neues
        let again = await TopicSorter(classifier: FakeClassifier(), defaults: d).sort([story("DAX auf Rekord")])
        XCTAssertTrue(again.isEmpty)
    }

    func testDoesNothingWhenUnavailableOrOff() async {
        let d = UserDefaults(suiteName: UUID().uuidString)!
        let r1 = await TopicSorter(classifier: UnavailableClassifier(), defaults: d).sort([story("Wahl")])
        XCTAssertTrue(r1.isEmpty)
        let s = TopicSorter(classifier: FakeClassifier(), defaults: d)
        s.enabled = false
        let r2 = await s.sort([story("Wahl")])
        XCTAssertTrue(r2.isEmpty)
    }

    func testFilterUsesSortedTopic() {
        let s = story("Wahl in Wien")
        var info = StoryInfo(countries: ["AT"])
        XCTAssertFalse(Desk.matches(s, info: info, filter: NewsFilter(topic: .politik)))
        info.sortedTopic = .politik
        XCTAssertTrue(Desk.matches(s, info: info, filter: NewsFilter(topic: .politik)))
    }
}
