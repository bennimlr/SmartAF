import XCTest
@testable import SmartAF

final class CountryFactsTests: XCTestCase {
    func testWorldBankLatestValueAndISO3() {
        let json = """
        [{"page":1,"pages":1,"per_page":500,"total":3},
         [{"indicator":{"id":"SP.POP.TOTL","value":"Population, total"},"country":{"id":"AT","value":"Austria"},"countryiso3code":"AUT","date":"2024","value":9177982,"unit":"","obs_status":"","decimal":0},
          {"indicator":{"id":"SP.POP.TOTL","value":"Population, total"},"country":{"id":"1W","value":"World"},"countryiso3code":"WLD","date":"2024","value":8142056446,"unit":"","obs_status":"","decimal":0},
          {"indicator":{"id":"SP.POP.TOTL","value":"Population, total"},"country":{"id":"XK","value":"Kosovo"},"countryiso3code":"XKX","date":"2024","value":null,"unit":"","obs_status":"","decimal":0}]]
        """
        let (values, iso3) = CountryFacts.parseWorldBank(Data(json.utf8))
        XCTAssertEqual(values["AT"]?.0, 9177982)
        XCTAssertEqual(values["AT"]?.1, 2024)
        XCTAssertNil(values["1W"], "Welt ist kein Land")
        XCTAssertNil(values["XK"], "ohne Wert")
        XCTAssertEqual(iso3["AT"], "AUT")
    }

    func testIMFTakesCurrentYearOrLatestBefore() {
        let json = #"{"values":{"PCPIPCH":{"AUT":{"2023":7.7,"2024":2.9,"2025":3.5,"2026":2.4,"2030":2.0},"VEN":{"2019":19906}}},"api":{"version":"1"}}"#
        let r = CountryFacts.parseIMF(Data(json.utf8), indicator: "PCPIPCH", year: 2026)
        XCTAssertEqual(r["AUT"]?.0, 2.4); XCTAssertEqual(r["AUT"]?.1, 2026)
        XCTAssertEqual(r["VEN"]?.1, 2019)
    }

    func testFormatting() {
        XCTAssertEqual(CountryFacts.format(9_177_982, .people), "9,2 Mio.")
        XCTAssertEqual(CountryFacts.format(1_430_000_000, .people), "1,43 Mrd.")
        XCTAssertEqual(CountryFacts.format(27_720_000_000_000, .usd), "27,72 Bio. $")
        XCTAssertEqual(CountryFacts.format(516_000_000_000, .usd), "516 Mrd. $")
        XCTAssertEqual(CountryFacts.format(2.4, .percent), "2,4 %")
    }
}
