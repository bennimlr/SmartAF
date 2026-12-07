import XCTest
@testable import SmartAF

@MainActor
final class StoryArchiveTests: XCTestCase {
    private func article(_ title: String, _ hoursAgo: Double, outlet: String = "orf", id: String? = nil) -> Article {
        let link = URL(string: "https://example.org/" + (id ?? UUID().uuidString))!
        return Article(id: link.absoluteString, title: title, summary: "", link: link, published: .now.addingTimeInterval(-hoursAgo * 3600),
                       imageURL: nil, feedID: outlet, outletID: outlet, topic: .politik, language: "de", scope: nil)
    }

    private func story(_ articles: [Article]) -> Story { Story(id: articles.map(\.id).min()!, articles: articles) }

    /// Füllmaterial, damit Allerweltswörter wie „Regierung“ häufig und damit nicht selten sind
    private func filler(_ n: Int) -> [Story] {
        (0..<n).map { i in story([article("Regierung beschließt Paket Nummer \(i) zu Thema\(i)", 200 + Double(i))]) }
    }

    func testFindsEarlierReportsOnSameTopic() {
        let archive = StoryArchive(url: nil)
        let old1 = story([article("Eisenkot gründet neue Partei in Israel", 72)])
        let old2 = story([article("Umfrage: Eisenkot-Partei vor Netanjahu", 30)])
        let unrelated = story([article("Hochwasser in Kärnten: Pegel steigen", 40)])
        archive.record(filler(120) + [old1, old2, unrelated])

        let now = story([article("Eisenkot will Israel mit Minderheitsregierung führen", 1),
                         article("Eisenkot announces he can form government in Israel", 2, outlet: "guardian")])
        archive.record([now])
        let past = archive.history(for: now)
        XCTAssertTrue(past.contains { $0.title.hasPrefix("Eisenkot gründet") })
        XCTAssertFalse(past.contains { $0.title.contains("Hochwasser") })
        XCTAssertFalse(past.contains { $0.title.contains("Minderheitsregierung") }, "die Meldung selbst nicht")
        XCTAssertFalse(past.contains { $0.title.hasPrefix("Umfrage") }, "nur ein gemeinsames Stichwort")
    }

    func testCommonWordsAloneDoNotMatch() {
        let archive = StoryArchive(url: nil)
        archive.record(filler(200))
        let now = story([article("Regierung beschließt Paket für Pflege", 1)])
        XCTAssertTrue(archive.history(for: now).isEmpty, "nur häufige Wörter gemeinsam")
    }

    func testSameStoryIsUpdatedNotDuplicatedAndOldOnesExpire() {
        let archive = StoryArchive(url: nil)
        let a = article("Sturm trifft Küste von Florida", 5, id: "a")
        archive.record([story([a])])
        archive.record([story([a, article("Hurricane hits Florida coast", 4, outlet: "bbc", id: "b")])])
        XCTAssertEqual(archive.records.count, 1)
        XCTAssertEqual(archive.records.values.first?.outlets, 2)
        archive.record([], now: .now.addingTimeInterval(31 * 86400))
        XCTAssertTrue(archive.records.isEmpty)
    }

    func testTwoIncidentalWordsInLongTitleDoNotMatch() {
        let archive = StoryArchive(url: nil)
        let gas = story([article("US gas giant says reforms could spark pipeline blitz to meet rising demand", 30)])
        archive.record(filler(120) + [gas])
        let now = story([article("Trump demands giant Fed rate cut", 1), article("Trump says economy needs a giant rate cut", 2, outlet: "yahoo")])
        XCTAssertTrue(archive.history(for: now).isEmpty)
    }
}
