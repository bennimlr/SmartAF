import XCTest
@testable import SmartAF

@MainActor
final class SessionTests: XCTestCase {
    private func defaults() -> UserDefaults {
        let d = UserDefaults(suiteName: "SessionTests-\(UUID().uuidString)")!
        return d
    }

    func testViewModeIsRememberedPerWebsite() {
        let d = defaults()
        let a = URL(string: "https://www.derstandard.at/story/1")!
        let b = URL(string: "https://derstandard.at/story/2")!
        XCTAssertFalse(ViewPreference.prefersWeb(a, defaults: d), "Standard ist Lesemodus")
        ViewPreference.set(web: true, for: a, defaults: d)
        XCTAssertTrue(ViewPreference.prefersWeb(b, defaults: d), "gilt für die ganze Website, mit und ohne www")
        XCTAssertFalse(ViewPreference.prefersWeb(URL(string: "https://orf.at/x")!, defaults: d))
        ViewPreference.set(web: false, for: b, defaults: d)
        XCTAssertFalse(ViewPreference.prefersWeb(a, defaults: d))
    }

    func testLastSessionIsRestored() {
        let d = defaults()
        let m = AppModel()
        m.tab = .news
        m.openStoryID = "s1"; m.selectedArticleID = "a1"
        m.read(ReaderTarget(url: URL(string: "https://orf.at/stories/1")!, title: "Meldung", source: "ORF"))
        m.read(ReaderTarget(url: URL(string: "https://example.org/doc.pdf")!, title: "PDF"))
        m.session.save(defaults: d)

        let restored = AppModel()
        restored.restore(AppSession.load(defaults: d)!)
        XCTAssertEqual(restored.tab, .news)
        XCTAssertEqual(restored.openStoryID, "s1")
        XCTAssertEqual(restored.readerStack.map(\.url.absoluteString), ["https://orf.at/stories/1", "https://example.org/doc.pdf"])
        XCTAssertEqual(restored.reader?.kind, .pdf)
        XCTAssertEqual(restored.readerStack.first?.source, "ORF")
    }

    func testNoRestoreInTests() {
        XCTAssertTrue(AppSession.launchedWithArguments)
    }
}
