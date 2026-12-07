import XCTest
@testable import SmartAF

@MainActor
final class SourceSettingsTests: XCTestCase {
    private func fresh() -> SourceSettings {
        let d = UserDefaults(suiteName: "SourceSettingsTests-\(UUID().uuidString)")!
        return SourceSettings(defaults: d)
    }

    func testEveryOutletWithFeedsHasAccessLevel() {
        let catalog = Catalog.shared
        for o in SourceSettings.outletsWithFeeds(catalog) {
            XCTAssertNotNil(o.access.flatMap(AccessLevel.init(rawValue:)), "\(o.id) ohne gültigen Zugang")
        }
        XCTAssertEqual(catalog.outlet("nyt")?.accessLevel, .abo)
        XCTAssertEqual(catalog.outlet("orf")?.accessLevel, .frei)
        XCTAssertEqual(catalog.outlet("zeit")?.accessLevel, .teilweise)
    }

    func testAccessFilter() {
        let s = fresh(), c = Catalog.shared
        XCTAssertTrue(s.shows("nyt", catalog: c))
        s.accessFilter = .ohnePremium
        XCTAssertFalse(s.shows("nyt", catalog: c))
        XCTAssertTrue(s.shows("zeit", catalog: c))
        s.accessFilter = .nurGratis
        XCTAssertFalse(s.shows("zeit", catalog: c))
        XCTAssertTrue(s.shows("orf", catalog: c))
        XCTAssertTrue(s.shows("paket-feed-ohne-medium", catalog: c), "Paket-Feeds bleiben an")
    }

    func testSwitchingOutletsOffAndOnPersists() {
        let d = UserDefaults(suiteName: "SourceSettingsTests-\(UUID().uuidString)")!
        let s = SourceSettings(defaults: d)
        s.set("bbc", on: false)
        XCTAssertFalse(s.shows("bbc", catalog: .shared))
        XCTAssertFalse(SourceSettings(defaults: d).isOn("bbc"))
        s.setAll(["bbc", "orf"], on: false)
        s.setAll(["bbc"], on: true)
        XCTAssertTrue(s.isOn("bbc"))
        XCTAssertFalse(s.isOn("orf"))
    }

    func testActiveFeedsFollowSettings() {
        let s = fresh()
        let store = NewsStore()
        store.sources = s
        let all = store.activeFeeds.count
        s.accessFilter = .nurGratis
        XCTAssertLessThan(store.activeFeeds.count, all)
        XCTAssertFalse(store.activeFeeds.contains { $0.outlet == "ft" })
    }
}
