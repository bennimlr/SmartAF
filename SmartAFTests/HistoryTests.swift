import XCTest
@testable import SmartAF

@MainActor
final class HistoryTests: XCTestCase {
    func testProgressDoneAndKeys() {
        let h = History(file: nil)
        let a = URL(string: "https://orf.at/stories/1/?utm_source=x#top")!
        h.opened(a, kind: .article)
        XCTAssertEqual(h.entry(URL(string: "https://orf.at/stories/1")!)?.done, false, "Tracking-Parameter und / am Ende zählen nicht")
        h.progress(a, kind: .article, fraction: 0.5)
        XCTAssertFalse(h.entry(a)!.done)
        h.progress(a, kind: .article, fraction: 0.85)
        XCTAssertTrue(h.entry(a)!.done)
        h.setDone(a, kind: .article, false)
        XCTAssertFalse(h.entry(a)!.done)
    }

    func testVideoKeepsPositionForResume() {
        let h = History(file: nil)
        let v = URL(string: "https://www.youtube.com/watch?v=abc")!
        h.progress(v, kind: .video, fraction: 0.3, position: 120)
        h.progress(v, kind: .video, fraction: 0.31, position: 125)
        XCTAssertEqual(h.entry(v)?.position, 125)
        XCTAssertFalse(h.entry(v)!.done)
        h.progress(v, kind: .video, fraction: 0.95, position: 600)
        XCTAssertTrue(h.entry(v)!.done)
        XCTAssertEqual(ProgressBadge.doneText(.video), "Angeschaut")
        XCTAssertEqual(ProgressBadge.doneText(.audio), "Gehört")
    }
}
