import XCTest
@testable import SmartAF

final class FactCheckTests: XCTestCase {
    private func item(_ title: String, daysAgo: Double, feed: String = "correctiv") -> Listening.Item {
        let show = Listening.Show(id: feed, name: feed, source: feed, kind: .podcast, lang: "de", feed: URL(string: "https://example.org/\(feed)")!)
        let e = Episode(id: title, title: title, summary: "", published: Date(timeIntervalSince1970: 1_800_000_000 - daysAgo * 86400),
                        audio: nil, transcript: nil, link: URL(string: "https://example.org/\(abs(title.hashValue))"), image: nil)
        return Listening.Item(show: show, episode: e)
    }

    func testBundledFeeds() {
        XCTAssertGreaterThanOrEqual(FactChecks.feeds.count, 5)
        XCTAssertEqual(Set(FactChecks.feeds.map(\.id)).count, FactChecks.feeds.count)
    }

    func testOnlyRecentAndOnePerOutlet() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let keys = Listening.keywords(title: "Ukraine: Russland greift Kiew an", countries: ["UA"])
        let items = [
            item("Nein, dieses Video zeigt keinen Angriff auf Kiew", daysAgo: 3),
            item("Falsches Foto aus der Ukraine verbreitet", daysAgo: 10),
            item("Altes Video aus Kiew", daysAgo: 400, feed: "apa"),
            item("Gefälschtes Zitat zu Russland und der Ukraine", daysAgo: 20, feed: "afp"),
        ]
        let m = FactChecks.matches(keys, in: items, now: now)
        XCTAssertEqual(m.count, 2)
        XCTAssertEqual(Set(m.map(\.item.show.id)), ["correctiv", "afp"])
        XCTAssertFalse(m.contains { $0.item.episode.title == "Altes Video aus Kiew" })
    }
}
