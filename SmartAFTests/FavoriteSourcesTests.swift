import XCTest
@testable import SmartAF

@MainActor
final class FavoriteSourcesTests: XCTestCase {
    func testSaveWholeSourcesNotSingleArticles() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("quellen-\(UUID().uuidString).json")
        let fav = FavoriteSources(file: file)
        let orf = Catalog.shared.outlet("orf")
        let a = try XCTUnwrap(FavoriteSources.source(for: URL(string: "https://orf.at/stories/123/")!, name: "ORF", outlet: orf))
        let b = try XCTUnwrap(FavoriteSources.source(for: URL(string: "https://www.orf.at/stories/999/")!, name: "ORF", outlet: orf))
        XCTAssertEqual(a.id, b.id, "zwei Artikel, eine Quelle")
        fav.toggle(a)
        XCTAssertTrue(fav.contains(b.id))
        XCTAssertEqual(fav.sources.count, 1)

        let site = try XCTUnwrap(FavoriteSources.source(for: URL(string: "https://www.bpb.de/themen/x")!, name: "bpb", outlet: nil))
        XCTAssertEqual(site.id, "bpb.de")
        XCTAssertEqual(site.homepage?.absoluteString, "https://bpb.de")
        fav.toggle(site)

        let reloaded = FavoriteSources(file: file)
        XCTAssertEqual(reloaded.sources.map(\.id), ["bpb.de", "orf"], "gespeichert, neueste zuerst")
        reloaded.toggle(site)
        XCTAssertFalse(reloaded.contains("bpb.de"), "zweiter Klick entfernt")
    }
}
