import XCTest
@testable import SmartAF

@MainActor
final class BackTests: XCTestCase {
    func testBackClosesReaderOneByOne() {
        let m = AppModel()
        m.read(ReaderTarget(url: URL(string: "https://a.example/1")!))
        m.read(ReaderTarget(url: URL(string: "https://a.example/2")!))
        m.goBack()
        XCTAssertEqual(m.reader?.url.absoluteString, "https://a.example/1")
        m.goBack()
        XCTAssertNil(m.reader)
    }

    func testPageGoesBackFirst() {
        let m = AppModel()
        let t = ReaderTarget(url: URL(string: "https://a.example/1")!)
        m.read(t)
        var pages = 2
        m.pageBack[t.id] = { if pages > 1 { pages -= 1; return true }; return false }
        m.goBack()
        XCTAssertNotNil(m.reader, "erst innerhalb der Webseite zurück")
        m.goBack()
        XCTAssertNil(m.reader)
    }

    func testBackLeavesStoryAndLearnPages() {
        let m = AppModel()
        m.tab = .news; m.openStoryID = "x"
        m.goBack(); XCTAssertNil(m.openStoryID)
        m.tab = .lernen; m.learnCategoryID = "geschichte"; m.learnPackID = "boerse"
        m.goBack(); XCTAssertNil(m.learnPackID); XCTAssertEqual(m.learnCategoryID, "geschichte")
        m.goBack(); XCTAssertNil(m.learnCategoryID)
    }

    func testBackReturnsToWhereStoryWasOpened() {
        let m = AppModel()
        m.tab = .heute
        m.open(storyID: "a", articleID: "a1")
        XCTAssertEqual(m.tab, .news)
        m.open(storyID: "b", articleID: "b1")   // andere Perspektive
        m.goBack()
        XCTAssertEqual(m.openStoryID, "a"); XCTAssertEqual(m.selectedArticleID, "a1"); XCTAssertEqual(m.tab, .news)
        m.goBack()
        XCTAssertNil(m.openStoryID); XCTAssertEqual(m.tab, .heute, "zurück auf Heute, nicht in die News-Liste")
        XCTAssertTrue(m.storyTrail.isEmpty)
    }

    func testBackFromMonitorAndFromNewsList() {
        let m = AppModel()
        m.tab = .monitor
        m.open(storyID: "a", articleID: nil)
        m.goBack()
        XCTAssertEqual(m.tab, .monitor); XCTAssertNil(m.openStoryID)
        m.tab = .news
        m.open(storyID: "c", articleID: nil)
        m.goBack()
        XCTAssertEqual(m.tab, .news); XCTAssertNil(m.openStoryID)
    }
}
