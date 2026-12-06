import XCTest
@testable import SmartAF

@MainActor
final class GlossaryTests: XCTestCase {
    func testCleanAddDedupeAndPersist() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("glossar-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let g = Glossary(file: file)
        XCTAssertEqual(Glossary.clean("  „Leitzins“, "), "Leitzins")
        XCTAssertNil(Glossary.clean("Das ist ein ganzer Satz mit viel zu vielen Wörtern drin"))
        XCTAssertNil(Glossary.clean("   "))

        let a = g.add("Leitzins", url: URL(string: "https://orf.at/x"), itemTitle: "EZB senkt Zinsen")
        XCTAssertNotNil(a)
        g.add("leitzins")                  // doppelt: nicht neu
        g.add("Österreichische Nationalbank")
        g.add("Anleihe")
        XCTAssertEqual(g.terms.count, 3)
        XCTAssertTrue(g.contains("LEITZINS"))
        g.setNote(a!.id, "Zins, zu dem sich Banken bei der Zentralbank Geld leihen")

        let groups = g.grouped()
        XCTAssertEqual(groups.map(\.letter), ["A", "L", "O"], "Ö steht bei O")
        XCTAssertEqual(g.grouped(query: "zentralbank").first?.terms.first?.term, "Leitzins", "Suche auch in eigener Notiz")

        let reloaded = Glossary(file: file)
        XCTAssertEqual(reloaded.terms.count, 3)
        XCTAssertEqual(reloaded.terms.first { $0.term == "Leitzins" }?.itemTitle, "EZB senkt Zinsen")
        reloaded.remove(a!.id)
        XCTAssertFalse(reloaded.contains("Leitzins"))
    }
}
