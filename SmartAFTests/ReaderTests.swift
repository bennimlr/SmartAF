import XCTest
@testable import SmartAF

final class ReaderTests: XCTestCase {
    func testGuessKind() {
        XCTAssertEqual(ReaderTarget.guessKind(URL(string: "https://www.youtube.com/watch?v=abc123")!), .video)
        XCTAssertEqual(ReaderTarget.guessKind(URL(string: "https://youtu.be/abc123")!), .video)
        XCTAssertEqual(ReaderTarget.guessKind(URL(string: "https://example.org/report.PDF")!), .pdf)
        XCTAssertEqual(ReaderTarget.guessKind(URL(string: "https://cdn.example.org/ep12.mp3")!), .audio)
        XCTAssertEqual(ReaderTarget.guessKind(URL(string: "https://orf.at/stories/1/")!), .article)
    }

    func testParsePastedLinks() {
        XCTAssertEqual(ReaderTarget.parse("orf.at/stories/1")?.absoluteString, "https://orf.at/stories/1")
        XCTAssertEqual(ReaderTarget.parse(" https://www.ft.com/x ")?.host(), "www.ft.com")
        XCTAssertNil(ReaderTarget.parse("news"))
        XCTAssertNil(ReaderTarget.parse("zwei wörter.at"))
    }

    func testPaletteOffersPastedLinkFirst() {
        let r = PaletteCommand.results(for: "https://youtu.be/abc")
        XCTAssertEqual(r.first?.hint, "Video ansehen")
    }

    func testParsesVTTAndSRT() {
        let vtt = "WEBVTT\n\n00:00:01.000 --> 00:00:04.000\n<v Anna>Hallo und willkommen.\n\n00:01:02.500 --> 00:01:05.000\nZweiter Teil."
        let l = Transcript.parse(Data(vtt.utf8))
        XCTAssertEqual(l.count, 2)
        XCTAssertEqual(l[0].text, "Hallo und willkommen.")
        XCTAssertEqual(l[1].start, 62.5, accuracy: 0.01)
        let srt = "1\n00:00:01,000 --> 00:00:02,000\nErster Satz.\n\n2\n00:00:03,000 --> 00:00:04,000\nZweiter Satz."
        XCTAssertEqual(Transcript.parse(Data(srt.utf8)).map(\.text), ["Erster Satz.", "Zweiter Satz."])
    }

    func testParsesYouTubeJSON3AndPodcastJSON() {
        let j = #"{"events":[{"tStartMs":0,"segs":[{"utf8":"at the time"}]},{"tStartMs":1500,"segs":[{"utf8":" of his death."}]}]}"#
        XCTAssertEqual(Transcript.parse(Data(j.utf8)).first?.text, "at the time  of his death.")
        let p = #"{"version":"1.0","segments":[{"startTime":0.5,"body":"Willkommen."}]}"#
        XCTAssertEqual(Transcript.parse(Data(p.utf8)).first?.start, 0.5)
    }

    func testClock() {
        XCTAssertEqual(Transcript.clock(65), "1:05")
        XCTAssertEqual(Transcript.clock(3723), "1:02:03")
    }

    func testReadabilityIsBundled() {
        XCTAssertTrue(ArticleController.readability.contains("function Readability"))
    }
}
