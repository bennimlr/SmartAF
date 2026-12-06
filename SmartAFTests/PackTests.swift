import XCTest
@testable import SmartAF

@MainActor
final class PackTests: XCTestCase {
    func bundled() throws -> String {
        let u = try XCTUnwrap(Bundle.main.url(forResource: "boerse", withExtension: "json", subdirectory: "data/pakete"))
        return try String(contentsOf: u, encoding: .utf8)
    }

    func testBoersePackParses() throws {
        let p = try Pack.parse(bundled())
        XCTAssertEqual(p.id, "boerse")
        XCTAssertGreaterThanOrEqual(p.steps.count, 4)
        XCTAssertTrue(p.warnings.isEmpty, "\(p.warnings)")
        XCTAssertTrue(p.newsFeeds.allSatisfy { $0.outlet != "pack" }, "alle Börse-Feeds sind bekannten Medien zugeordnet")
    }

    func testAcceptsCodeFenceAndRejectsBadInput() throws {
        let fenced = "Hier ist dein Paket:\n```json\n" + (try bundled()) + "\n```"
        XCTAssertEqual(try Pack.parse(fenced).title, "Börse")
        XCTAssertThrowsError(try Pack.parse("hallo"))
        XCTAssertThrowsError(try Pack.parse(#"{"format":"anders","version":1,"id":"x","title":"x","steps":[]}"#))
        let http = #"{"format":"smartaf-paket","version":1,"id":"x","title":"X","steps":[{"title":"a","resources":[{"title":"t","source":"s","kind":"artikel","url":"http://x.org"}]}]}"#
        XCTAssertThrowsError(try Pack.parse(http))
    }

    func testWarnsAboutWikipedia() throws {
        let wiki = #"{"format":"smartaf-paket","version":1,"id":"x","title":"X","steps":[{"title":"a","resources":[{"title":"t","source":"Wikipedia","kind":"artikel","url":"https://de.wikipedia.org/wiki/X"}]}]}"#
        XCTAssertEqual(try Pack.parse(wiki).warnings.count, 1)
    }

    func testStoreAddReplaceRemoveAndProgress() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = PackStore(dir: dir)
        XCTAssertTrue(store.packs.isEmpty)
        let p = try store.add(bundled())
        try store.add(bundled())   // gleiche ID ersetzt
        XCTAssertEqual(store.packs.count, 1)
        XCTAssertEqual(store.progress(p).done, 0)
        let first = p.steps[0].resources[0]
        store.toggleDone(PackStore.key(p, first))
        XCTAssertEqual(store.progress(p).done, 1)
        store.toggleDone(PackStore.key(p, first))
        XCTAssertFalse(store.newsFeeds.isEmpty)
        store.remove(p)
        XCTAssertTrue(store.packs.isEmpty)
    }

    func testPackFilterMatchesFeed() {
        let a = Article(id: "x", title: "DAX steigt", summary: "", link: URL(string: "https://x")!, published: .now, imageURL: nil,
                        feedID: "tagesschau-finanzen", outletID: "tagesschau", topic: .wirtschaft, language: "de", scope: nil)
        let s = Story(id: "s", articles: [a])
        XCTAssertTrue(Desk.matches(s, info: nil, filter: NewsFilter(feedIDs: ["tagesschau-finanzen"])))
        XCTAssertFalse(Desk.matches(s, info: nil, filter: NewsFilter(feedIDs: ["anderer"])))
    }
}
