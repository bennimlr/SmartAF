import XCTest
@testable import SmartAF

final class MarketTests: XCTestCase {
    func testParsesYahooChart() throws {
        let json = """
        {"chart":{"result":[{"meta":{"currency":"EUR","regularMarketPrice":24100.5,"chartPreviousClose":20000.0,"gmtoffset":3600},
        "timestamp":[1764000000,1764003600,1764086400,1764090000],"indicators":{"quote":[{"close":[23900.0,24000.0,null,24100.5]}]}}],"error":null}}
        """
        let item = Markets.Item(symbol: "^GDAXI", name: "DAX", kind: "index")
        let q = try XCTUnwrap(Markets.parse(Data(json.utf8), item: item))
        XCTAssertEqual(q.price, 24100.5)
        XCTAssertEqual(q.closes, [23900, 24000, 24100.5], "Lücken fallen weg")
        XCTAssertEqual(q.previousClose, 24000, "Schlusskurs des Vortags, nicht Stand vor 5 Tagen")
        XCTAssertEqual(q.change, 0.41875, accuracy: 0.0001)
        XCTAssertNil(Markets.parse(Data(#"{"chart":{"result":null}}"#.utf8), item: item))
    }

    func testConfigAndURLs() {
        XCTAssertGreaterThanOrEqual(Markets.config.items.count, 8)
        XCTAssertEqual(Markets.chartURL("^GDAXI")?.absoluteString, "https://query1.finance.yahoo.com/v8/finance/chart/%5EGDAXI?range=5d&interval=1h")
        XCTAssertEqual(Markets.chartURL("GC=F")?.absoluteString, "https://query1.finance.yahoo.com/v8/finance/chart/GC%3DF?range=5d&interval=1h")
    }
}
