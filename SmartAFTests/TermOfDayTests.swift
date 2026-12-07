import XCTest
@testable import SmartAF

final class TermOfDayTests: XCTestCase {
    func testBundledListLoads() {
        XCTAssertGreaterThanOrEqual(TermOfDay.file.terms.count, 60)
        XCTAssertEqual(Set(TermOfDay.file.sources.map(\.id)), ["bpb", "bundesbank"])
        XCTAssertTrue(TermOfDay.file.terms.filter { $0.source == "bundesbank" }.allSatisfy { $0.url?.hasPrefix("https://www.bundesbank.de/") == true })
    }

    func testIndexParsingAndResolving() {
        let html = """
        <ul><li><a class="x" href="/kurz-knapp/lexika/politiklexikon/17321/demokratie/"><span>Demokratie</span></a></li>
        <li><a href="https://www.bpb.de/kurz-knapp/lexika/politiklexikon/17256/bundesverfassungsgericht-bverfg/">Bundesverfassungsgericht (BVerfG)</a></li>
        <li><a href="/kurz-knapp/lexika/politiklexikon/17497/foederalismus/">F&ouml;deralismus</a></li>
        <li><a href="/themen/anderes/">Demokratie</a></li></ul>
        """
        let base = URL(string: "https://www.bpb.de/kurz-knapp/lexika/politiklexikon/")!
        let index = TermOfDay.parseIndex(html, base: base, linkPrefix: "/kurz-knapp/lexika/politiklexikon/")
        XCTAssertEqual(TermOfDay.resolve("Demokratie", in: index)?.absoluteString, "https://www.bpb.de/kurz-knapp/lexika/politiklexikon/17321/demokratie/")
        XCTAssertEqual(TermOfDay.resolve("Bundesverfassungsgericht", in: index)?.absoluteString, "https://www.bpb.de/kurz-knapp/lexika/politiklexikon/17256/bundesverfassungsgericht-bverfg/")
        XCTAssertNotNil(TermOfDay.resolve("Föderalismus", in: index))
        XCTAssertNil(TermOfDay.resolve("Bundesrat", in: index))
    }

    func testPickIsStablePerDayAndChangesDaily() {
        let c = (0..<10).map { (TermOfDay.Entry(term: "T\($0)", source: "bpb", url: nil), URL(string: "https://x.org/\($0)")!) }
        let d1 = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(TermOfDay.pick(c, date: d1)?.0.term, TermOfDay.pick(c.reversed(), date: d1)?.0.term)
        let next = d1.addingTimeInterval(86400)
        XCTAssertNotEqual(TermOfDay.pick(c, date: d1)?.0.term, TermOfDay.pick(c, date: next)?.0.term)
    }

    func testExcerptFromMeta() {
        let html = #"<head><meta name="description" content="Demokratie bedeutet Herrschaft des Volkes und ist heute die verbreitetste Staatsform."></head>"#
        XCTAssertEqual(TermOfDay.excerpt(in: html), "Demokratie bedeutet Herrschaft des Volkes und ist heute die verbreitetste Staatsform.")
        XCTAssertNil(TermOfDay.excerpt(in: #"<meta name="description" content="Deutschsprachige Homepage">"#))
    }
}
