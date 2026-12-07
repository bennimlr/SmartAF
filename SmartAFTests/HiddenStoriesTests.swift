import XCTest
@testable import SmartAF

@MainActor
final class HiddenStoriesTests: XCTestCase {
    private func article(_ id: String, _ title: String) -> Article {
        Article(id: id, title: title, summary: "", link: URL(string: "https://orf.at/\(id)")!, published: .now, imageURL: nil,
                feedID: "f", outletID: "orf", topic: .politik, language: "de", scope: nil)
    }

    func testHideRestoreAndPersist() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("hidden-\(UUID().uuidString).json")
        let store = HiddenStories(file: file)
        let story = Story(id: "1", articles: [article("1", "Budget beschlossen"), article("2", "Nationalrat beschließt Budget")])
        XCTAssertFalse(store.isHidden(story))
        store.hide(story)
        XCTAssertTrue(store.isHidden(story))
        // Gleiche Meldung mit neuem Bericht bleibt ausgeblendet
        XCTAssertTrue(store.isHidden(Story(id: "3", articles: [article("3", "Neu"), article("2", "Nationalrat beschließt Budget")])))
        XCTAssertEqual(HiddenStories(file: file).entries.count, 1, "wird gespeichert")
        store.restore(try XCTUnwrap(store.entries.first))
        XCTAssertFalse(store.isHidden(story))
        XCTAssertTrue(HiddenStories(file: file).entries.isEmpty)
    }

    func testOldEntriesAreForgotten() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("hidden-\(UUID().uuidString).json")
        let old = HiddenStories.Entry(title: "Alt", links: ["https://a.org/1"], hiddenAt: Date(timeIntervalSince1970: 0))
        try JSONEncoder().encode([old]).write(to: file)
        XCTAssertTrue(HiddenStories(file: file).entries.isEmpty)
    }
}
