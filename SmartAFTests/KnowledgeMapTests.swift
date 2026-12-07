import XCTest
@testable import SmartAF

final class KnowledgeMapTests: XCTestCase {
    func testEmptyActivityShowsAllCategoriesAsGaps() {
        let map = KnowledgeMap.build(KnowledgeMap.Activity())
        XCTAssertTrue(map.isEmpty)
        XCTAssertEqual(map.gaps.count, LearningCatalog.shared.categories.count)
    }

    func testConceptsCountriesAndEdges() throws {
        var a = KnowledgeMap.Activity()
        a.titles = ["EZB senkt Leitzins: Inflation in Österreich sinkt", "Inflation in Deutschland", "Leitzins"]
        let map = KnowledgeMap.build(a)
        let inflation = try XCTUnwrap(map.nodes.first { $0.id == "c:Inflation" })
        XCTAssertEqual(inflation.weight, 2)
        XCTAssertEqual(map.nodes.first { $0.id == "c:Zinsen & Notenbanken" }?.weight, 2)
        XCTAssertEqual(map.nodes.first { $0.id == "l:AT" }?.weight, 1)
        XCTAssertTrue(map.edges.contains(KnowledgeMap.Edge(a: "c:Inflation", b: "l:AT")))
        XCTAssertTrue(map.edges.contains { $0.a == "k:wirtschaft" && $0.b == "c:Inflation" }, "Inflation gehört zur Wirtschaft")
        XCTAssertFalse(map.gaps.contains { $0.id == "wirtschaft" })
        XCTAssertFalse(map.isEmpty)
    }

    func testOpenedResourceFillsCategory() throws {
        let r = try XCTUnwrap(LearningCatalog.shared.categories.first { $0.id == "mathe" }?.resources.first)
        var a = KnowledgeMap.Activity()
        a.opened = [History.key(r.url)]
        let map = KnowledgeMap.build(a)
        XCTAssertEqual(map.nodes.first { $0.id == "k:mathe" }?.weight, 1)
        XCTAssertFalse(map.gaps.contains { $0.id == "mathe" })
    }

    func testLayoutKeepsNodesInside() {
        var a = KnowledgeMap.Activity()
        a.titles = ["Klima und Energie in China", "Wahlen in Frankreich"]
        let map = KnowledgeMap.build(a)
        let size = CGSize(width: 900, height: 520)
        let pos = KnowledgeMap.layout(map, size: size)
        XCTAssertEqual(pos.count, map.nodes.count)
        for p in pos.values { XCTAssertTrue(p.x >= 0 && p.x <= size.width && p.y >= 0 && p.y <= size.height) }
    }

    func testDemoActivityFillsTheMap() {
        let map = KnowledgeMap.build(KnowledgeMap.demoActivity())
        XCTAssertFalse(map.isEmpty)
        XCTAssertGreaterThanOrEqual(map.nodes.filter { $0.kind == .concept }.count, 5)
        XCTAssertGreaterThanOrEqual(map.nodes.filter { $0.kind == .country }.count, 4)
    }
}
