import XCTest
@testable import SmartAF

final class ListeningTests: XCTestCase {
    private let show = Listening.Show(id: "s1", name: "Hintergrund", source: "Deutschlandfunk", kind: .podcast, lang: "de",
                                      feed: URL(string: "https://example.org/a.xml")!)
    private let other = Listening.Show(id: "s2", name: "Lectures", source: "LSE", kind: .vortrag, lang: "en",
                                       feed: URL(string: "https://example.org/b.xml")!)

    private func item(_ title: String, _ summary: String = "", show: Listening.Show? = nil, daysAgo: Double = 1) -> Listening.Item {
        let e = Episode(id: title, title: title, summary: summary, published: Date(timeIntervalSince1970: 1_800_000_000 - daysAgo * 86400),
                        audio: URL(string: "https://example.org/\(abs(title.hashValue)).mp3"), transcript: nil, link: nil, image: nil)
        return Listening.Item(show: show ?? self.show, episode: e)
    }

    func testBundledShowsLoadAndIncludeCatalogPodcasts() {
        XCTAssertGreaterThanOrEqual(Listening.bundled.count, 6)
        XCTAssertTrue(Listening.bundled.contains { $0.kind == .vortrag })
        XCTAssertEqual(Set(Listening.bundled.map(\.id)).count, Listening.bundled.count)
        let all = Listening.shows()
        XCTAssertGreaterThan(all.count, Listening.bundled.count)
        XCTAssertEqual(Set(all.map(\.feed)).count, all.count, "kein Feed doppelt")
    }

    func testStoryKeywords() {
        let k = Listening.keywords(title: "EZB senkt den Leitzins erneut", summary: "Die Inflation in der Eurozone sinkt.", countries: ["AT"])
        let labels = k.map(\.label)
        XCTAssertTrue(labels.contains("Zinsen & Notenbanken"))
        XCTAssertTrue(labels.contains("Inflation"))
        XCTAssertTrue(labels.contains("Österreich"))
        XCTAssertEqual(k.first { $0.label == "Zinsen & Notenbanken" }?.weight, 3)
        XCTAssertEqual(k.first { $0.label == "Inflation" }?.weight, 2)
    }

    func testDistinctiveWordsUseWordStartForLongWords() {
        let k = Listening.distinctive("Halbleiterherstellung in Europa: Regierung plant Milliarden")
        XCTAssertEqual(k.first?.triggers, ["halbleit"])
        XCTAssertFalse(k.contains { $0.label == "Regierung" || $0.label == "Milliarden" })
    }

    func testMatchingNeedsTwoKeywordsOrAStrongOne() {
        let keys = Listening.keywords(title: "EZB senkt den Leitzins", summary: "Inflation geht zurück", countries: ["DE"])
        let items = [
            item("Wie die EZB die Zinsen macht", "Geldpolitik und Inflation erklärt"),   // Titel + Text
            item("Ein Abend über Inflation"),                                           // nur ein schwaches Stichwort
            item("Gartenarbeit im Winter"),                                             // nichts
        ]
        let m = Listening.matches(keys, in: items)
        XCTAssertEqual(m.map(\.item.episode.title), ["Wie die EZB die Zinsen macht"])
        XCTAssertTrue(m[0].reason.hasPrefix("Zinsen & Notenbanken"))
    }

    func testAtMostTwoPerShowAndBestFirst() {
        let keys = [Listening.Keyword(label: "Taiwan", triggers: ["taiwan"], weight: 4)]
        let items = (0..<4).map { item("Taiwan Folge \($0)", daysAgo: Double($0)) } + [item("Taiwan and China", show: other, daysAgo: 30)]
        let m = Listening.matches(keys, in: items)
        XCTAssertEqual(m.count, 3)
        XCTAssertEqual(m.filter { $0.item.show.id == "s1" }.count, 2)
        XCTAssertEqual(m.first?.item.episode.title, "Taiwan Folge 0", "bei gleicher Punktzahl die neueste zuerst")
    }

    func testRecentEpisodesWinForNews() {
        let keys = [Listening.Keyword(label: "Israel", triggers: ["israel"], weight: 4)]
        let old = item("Israel vor der Wahl", daysAgo: 800)
        let new = item("Israel nach der Wahl", show: other, daysAgo: 10)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(Listening.matches(keys, in: [old, new], recentTo: now).first?.item.episode.title, "Israel nach der Wahl")
        XCTAssertEqual(Listening.matches(keys, in: [old, new], recentTo: now).first?.score, 11)
        XCTAssertEqual(Listening.matches(keys, in: [old, new]).map(\.score), [8, 8])
    }

    func testLongCollectionTitlesCountLess() {
        let keys = [Listening.Keyword(label: "Israel", triggers: ["israel"], weight: 3),
                    Listening.Keyword(label: "Wahlen", triggers: ["wahl"], weight: 3)]
        let long = item("Folge 430: Merz nach dem zweiten Wahlgang, warum Israel den Gaza-Streifen besetzen will, AfD-Einstufung und die Folgen, Papstwahl")
        let focused = item("Israel vor der Wahl", show: other)
        XCTAssertEqual(Listening.matches(keys, in: [long, focused]).map(\.item.episode.title).first, "Israel vor der Wahl")
        XCTAssertEqual(Listening.matches(keys, in: [long]).first?.score, 6)
    }

    func testPackKeywords() throws {
        let json = """
        {"format":"smartaf-lernpaket","version":1,"id":"halbleiter","title":"Halbleiterherstellung","steps":[
          {"title":"Was ist ein Mikrochip?","resources":[]},{"title":"Lithografie und Reinraum","resources":[]}]}
        """
        let pack = try JSONDecoder().decode(Pack.self, from: Data(json.utf8))
        let k = Listening.keywords(pack: pack)
        XCTAssertEqual(k.first?.weight, 4)
        XCTAssertTrue(k.contains { $0.triggers.contains("halbleit") })
        XCTAssertTrue(k.contains { $0.label == "Lithografie" })
        let m = Listening.matches(k, in: [item("Halbleiter: Europas Aufholjagd"), item("Wahlen in Frankreich")])
        XCTAssertEqual(m.map(\.item.episode.title), ["Halbleiter: Europas Aufholjagd"])
    }
}
