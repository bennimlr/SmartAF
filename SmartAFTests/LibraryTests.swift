import XCTest
import SwiftData
@testable import SmartAF

@MainActor
final class LibraryTests: XCTestCase {
    var container: ModelContainer!
    var lib: Library!

    override func setUp() async throws {
        container = try ModelContainer(for: SavedItem.self, Highlight.self, Note.self,
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        lib = Library(context: container.mainContext)
    }

    let target = ReaderTarget(url: URL(string: "https://orf.at/stories/1")!, title: "Budget beschlossen", source: "ORF")

    func testSaveToggles() {
        XCTAssertFalse(lib.isSaved(target.url))
        XCTAssertTrue(lib.toggleSaved(target))
        XCTAssertTrue(lib.isSaved(target.url))
        XCTAssertFalse(lib.toggleSaved(target))
        XCTAssertFalse(lib.isSaved(target.url))
    }

    func testHighlightsWithNoteAndTimestamp() throws {
        lib.highlight(target, quote: "  Der Nationalrat hat das Budget beschlossen.  ", note: "wichtig")
        lib.highlight(target, quote: "   ")   // leer: wird ignoriert
        let video = ReaderTarget(url: URL(string: "https://youtu.be/x")!, title: "Video")
        lib.highlight(video, quote: "At the time of his death", timestamp: 6)
        let h = lib.highlights(for: target.url)
        XCTAssertEqual(h.count, 1)
        XCTAssertEqual(h[0].quote, "Der Nationalrat hat das Budget beschlossen.")
        XCTAssertEqual(h[0].note, "wichtig")
        XCTAssertEqual(lib.highlights(for: video.url).first?.timestamp, 6)
        XCTAssertEqual(lib.highlights(for: video.url).first?.kind, "video")
    }

    func testNotes() throws {
        let n = lib.newNote(body: "Erste Zeile\nmehr")
        XCTAssertEqual(n.displayTitle, "Erste Zeile")
        n.title = "Titel"
        XCTAssertEqual(n.displayTitle, "Titel")
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<Note>()), 1)
        lib.delete(n)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<Note>()), 0)
    }

    func testJSStringEscaping() {
        XCTAssertEqual(ArticleController.jsString("a\"b\nc"), "\"a\\\"b\\nc\"")
    }

    func testNotesForPageStickyAndColor() {
        lib.newNote(body: "frei")
        let sticky = lib.newNote(body: "Haft", page: target, posY: 0.4, color: .rosa)
        lib.newNote(body: "zur Seite", page: target)
        let page = lib.notes(for: target.url)
        XCTAssertEqual(page.count, 2)
        XCTAssertEqual(page.filter(\.isSticky).map(\.body), ["Haft"])
        XCTAssertEqual(sticky.color, "rosa")
        XCTAssertEqual(sticky.itemTitle, "Budget beschlossen")
        XCTAssertEqual(lib.note(id: sticky.id)?.body, "Haft")
        XCTAssertEqual(NoteColor("unbekannt"), .gelb)
    }
}
