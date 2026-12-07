import XCTest
import SwiftData
@testable import SmartAF

@MainActor
final class NotebookTests: XCTestCase {
    var container: ModelContainer!
    var lib: Library!

    override func setUp() async throws {
        container = try ModelContainer(for: SavedItem.self, Highlight.self, Note.self,
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        lib = Library(context: container.mainContext)
    }

    private var highlights: [Highlight] { (try? container.mainContext.fetch(FetchDescriptor<Highlight>())) ?? [] }
    private var notes: [Note] { (try? container.mainContext.fetch(FetchDescriptor<Note>())) ?? [] }

    let orf = ReaderTarget(url: URL(string: "https://orf.at/stories/1")!, title: "Budget beschlossen", source: "ORF")
    let pod = ReaderTarget(url: URL(string: "https://example.org/folge.mp3")!, title: "Folge 12", source: "Deutschlandfunk", kind: .audio)

    func testGroupsByPageInReadingOrderAndOwnNotesLast() throws {
        let a = try XCTUnwrap(lib.highlight(orf, quote: "Erster Satz", note: "wichtig"))
        let b = try XCTUnwrap(lib.highlight(orf, quote: "Zweiter Satz"))
        let c = try XCTUnwrap(lib.highlight(pod, quote: "Im Podcast gesagt", timestamp: 75))
        let sticky = lib.newNote(body: "Haftnotiz zum Budget", page: orf, posY: 0.2)
        let own = lib.newNote(body: "Eigener Gedanke")
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        a.createdAt = t0; b.createdAt = t0.addingTimeInterval(60); sticky.createdAt = t0.addingTimeInterval(30)
        c.createdAt = t0.addingTimeInterval(-3600); own.createdAt = t0.addingTimeInterval(9999)

        let pages = Notebook.pages(highlights: highlights, notes: notes)
        XCTAssertEqual(pages.map(\.title), ["Budget beschlossen", "Folge 12", Notebook.ownNotesTitle])
        XCTAssertEqual(pages[0].entries.map(\.text), ["Erster Satz wichtig", " Haftnotiz zum Budget", "Zweiter Satz "])
        XCTAssertEqual(pages[0].highlightCount, 2)
        XCTAssertEqual(pages[0].source, "ORF")
        XCTAssertEqual(pages[1].target?.kind, .audio)
        XCTAssertNil(pages[2].target)
    }

    func testSearchKeepsMatchingEntriesOrWholePage() {
        lib.highlight(orf, quote: "Das Budget steigt")
        lib.highlight(orf, quote: "Die Opposition kritisiert")
        lib.highlight(pod, quote: "Etwas ganz anderes")
        XCTAssertEqual(Notebook.pages(highlights: highlights, notes: notes, query: "opposition").flatMap(\.entries).map(\.text), ["Die Opposition kritisiert "])
        XCTAssertEqual(Notebook.pages(highlights: highlights, notes: notes, query: "ORF").first?.entries.count, 2, "Treffer im Seitentitel oder in der Quelle zeigt die ganze Seite")
        XCTAssertTrue(Notebook.pages(highlights: highlights, notes: notes, query: "xyz").isEmpty)
    }

    func testMarkdownExport() throws {
        lib.highlight(orf, quote: "Zeile eins\nZeile zwei", note: "Meine Notiz")
        lib.highlight(pod, quote: "Gesagt", timestamp: 75)
        lib.newNote(body: "Später nachlesen").title = "Idee"
        let md = Notebook.markdown(Notebook.pages(highlights: highlights, notes: notes))
        XCTAssertTrue(md.hasPrefix("# Notizbuch"))
        XCTAssertTrue(md.contains("## Budget beschlossen\n\nORF · https://orf.at/stories/1\n"))
        XCTAssertTrue(md.contains("> Zeile eins\n> Zeile zwei\n\nMeine Notiz\n"))
        XCTAssertTrue(md.contains("> [1:15] Gesagt"))
        XCTAssertTrue(md.contains("## \(Notebook.ownNotesTitle)\n\n**Idee**\nSpäter nachlesen"))
    }
}
