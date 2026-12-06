import XCTest
@testable import SmartAF

final class MonitorTests: XCTestCase {
    private func story(_ id: String, _ title: String, outlets: [String], topic: Topic = .politik, hoursAgo: Double = 1) -> Story {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let arts = outlets.enumerated().map { i, o in
            Article(id: "\(id)-\(i)", title: title, summary: "", link: URL(string: "https://\(o).example/\(id)")!,
                    published: now.addingTimeInterval(-hoursAgo * 3600), imageURL: nil, feedID: o, outletID: o,
                    topic: topic, language: "de", scope: nil)
        }
        return Story(id: id, articles: arts)
    }

    func testStatesCountLayersAndPeriod() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let a = story("a", "Ukraine: Russland greift Kiew mit Drohnen an", outlets: ["orf", "zeit", "bbc"])
        let b = story("b", "Polen erhält neue Finanzhilfe der EU", outlets: ["dw"], topic: .wirtschaft)
        let c = story("c", "USA: Senat beschließt Haushalt", outlets: ["nyt", "wapo"])
        let old = story("d", "Ukraine: alte Meldung", outlets: ["orf"], hoursAgo: 100)
        let info: [String: StoryInfo] = ["a": StoryInfo(countries: ["UA"]), "b": StoryInfo(countries: ["PL", "EU"]),
                                          "c": StoryInfo(countries: ["US"]), "d": StoryInfo(countries: ["UA"])]
        let all = Monitor.states(stories: [a, b, c, old], info: info, layer: .alle, period: .twoDays, now: now)
        XCTAssertEqual(all.first?.id, "UA")
        XCTAssertEqual(all.first?.stories.map(\.id), ["a"], "alte Meldung außerhalb von 48 Std.")
        XCTAssertEqual(all.first?.reports, 3)
        XCTAssertEqual(all.map(\.id).prefix(2), ["UA", "US"], "meistberichtet zuerst")
        XCTAssertEqual(Set(all.map(\.id)), ["UA", "PL", "EU", "US"])

        let conflicts = Monitor.states(stories: [a, b, c], info: info, layer: .konflikte, period: .twoDays, now: now)
        XCTAssertEqual(conflicts.map(\.id), ["UA"], "nur die Meldung mit Drohnenangriff")

        let econ = Monitor.states(stories: [a, b, c], info: info, layer: .wirtschaft, period: .twoDays, now: now)
        XCTAssertEqual(Set(econ.map(\.id)), ["PL", "EU"])

        let week = Monitor.states(stories: [a, old], info: info, layer: .alle, period: .week, now: now)
        XCTAssertEqual(week.first { $0.id == "UA" }?.stories.count, 2)
    }

    func testEveryDetectableCountryHasAMapPosition() {
        for c in Geo.countries { XCTAssertNotNil(Monitor.centers[c.id], "Kein Kartenpunkt für \(c.id)") }
    }

    func testSourceCounterAveragesOnlyRatedOutlets() {
        func outlet(_ id: String, _ trust: Int?) -> Outlet {
            Outlet(id: id, name: id, country: "AT", type: "zeitung",
                   survey: trust.map { Outlet.Survey(trust: $0, neither: nil, distrust: nil, basis: "dnr") }, leaning: nil, reprimands: nil)
        }
        let cat = ["orf": outlet("orf", 70), "zeit": outlet("zeit", 60), "blog": outlet("blog", nil)]
        let s = Monitor.sources(["orf", "zeit", "blog", "orf"], catalog: { cat[$0] })
        XCTAssertEqual(s, Monitor.Sources(outlets: 3, trust: 65, rated: 2))
        XCTAssertNil(Monitor.sources(["blog"], catalog: { cat[$0] }).trust)
    }

    func testColumnsGroupByRegionWithoutDuplicates() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let a = story("a", "EU und Ukraine verhandeln", outlets: ["orf", "zeit"])
        let b = story("b", "USA: Senat beschließt Haushalt", outlets: ["nyt"])
        let c = story("c", "Brasilien wählt", outlets: ["bbc"])
        let info: [String: StoryInfo] = ["a": StoryInfo(countries: ["EU", "UA"]), "b": StoryInfo(countries: ["US"]), "c": StoryInfo(countries: ["BR"])]
        let states = Monitor.states(stories: [a, b, c], info: info, layer: .alle, period: .twoDays, now: now)
        let cols = Dictionary(uniqueKeysWithValues: Monitor.columns(states).map { ($0.id, $0.stories.map(\.id)) })
        XCTAssertEqual(cols["europa"], ["a"], "EU und Ukraine zählen einmal")
        XCTAssertEqual(cols["usa"], ["b"])
        XCTAssertEqual(cols["latein"], ["c"])
        XCTAssertEqual(cols["asien"], [])
        XCTAssertEqual(Monitor.columns(states).first?.title, "USA & Kanada")
    }

    func testConflictsLoadFromCFRSnapshot() {
        XCTAssertEqual(Conflicts.all.count, 27)
        XCTAssertFalse(Conflicts.file.asOf.isEmpty)
        XCTAssertTrue(Conflicts.file.sourceURL.hasPrefix("https://www.cfr.org/"))
        XCTAssertEqual(Conflicts.touching("UA").map(\.id), ["ukraine"])
        XCTAssertEqual(Set(Conflicts.touching("PK").map(\.id)), ["afghanistan-pakistan", "india-pakistan"])
        XCTAssertEqual(Conflicts.all.first { $0.id == "sudan" }?.status, .worsening)
        for c in Conflicts.all {
            XCTAssertTrue((-90...90).contains(c.lat) && (-180...180).contains(c.lon), c.id)
        }
    }
}
